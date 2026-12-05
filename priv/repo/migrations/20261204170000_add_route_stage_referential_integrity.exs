defmodule VirtualStage.Repo.Migrations.AddRouteStageReferentialIntegrity do
  use Ecto.Migration

  @moduledoc """
  Enforces the platform's Route / Stage / Driving / Riding data relations in
  PostgreSQL, using the canonical corridor graph in `VirtualStage.RouteCatalog`
  as the source of truth.

    * `stages`  – one row per named pickup landmark (Stage) with its area + point.
    * `routes`  – one row per corridor (Route): canonical origin/destination
      stages plus the ordered waypoint names used for polyline matching.
    * `trips`   – a Driving listing: belongs to a driver + that driver's vehicle,
      references the Stage it departs from and the Stage it arrives at, and is
      linked to the Route corridor when the pair is a catalogued corridor.
    * `bookings`– a Riding reservation: belongs to a trip and a traveler who is
      not the trip's driver.

  Triggers keep legacy string columns (`origin_name` / `destination_name`) and
  the new foreign keys in sync, so existing application code keeps working while
  the DB rejects rows that break the relations.

  Seeded from `lib/virtual_stage/route_catalog.ex` at migration time; when the
  catalog changes, add a follow-up data migration (do not hand-edit prod data).
  """

  @utc_now "(NOW() AT TIME ZONE 'UTC')"

  # {name, area, lat, lng} — mirrors RouteCatalog.stages/0
  @stages [
    {"Ruiru Stage", "Ruiru", -1.1468, 36.9612},
    {"Kahawa Wendani", "Thika Road", -1.1932, 36.9306},
    {"Kasarani Stage", "Thika Road", -1.2217, 36.8977},
    {"Thika Road Mall", "Thika Road", -1.2170, 36.8900},
    {"Juja Stage", "Juja", -1.1018, 37.0144},
    {"Githurai 45", "Thika Road", -1.2090, 36.9290},
    {"Muthaiga Stage", "Muthaiga", -1.2470, 36.8400},
    {"Afya Centre CBD", "Nairobi CBD", -1.2864, 36.8230},
    {"Railways Stage CBD", "Nairobi CBD", -1.2920, 36.8260},
    {"Westlands Stage", "Westlands", -1.2650, 36.8030},
    {"Kangemi Stage", "Waiyaki Way", -1.2680, 36.7480},
    {"Waiyaki Way Stage", "Waiyaki Way", -1.2640, 36.7900},
    {"South B Stage", "Mombasa Road", -1.3167, 36.8333},
    {"Nyayo Stadium", "Mombasa Road", -1.3040, 36.8230},
    {"Mlolongo Stage", "Mombasa Road", -1.3940, 36.9430},
    {"Karen Stage", "Karen", -1.3190, 36.7070},
    {"Rongai Stage", "Rongai", -1.3950, 36.7490},
    {"Ruaka Stage", "Kiambu Road", -1.2050, 36.7800},
    {"Kikuyu Stage", "Kikuyu", -1.2460, 36.6680}
  ]

  # {corridor key, ordered waypoint stage names} — mirrors RouteCatalog.@corridors
  @corridors [
    {"ruiru-cbd",
     ["Ruiru Stage", "Kahawa Wendani", "Kasarani Stage", "Muthaiga Stage", "Afya Centre CBD"]},
    {"juja-cbd",
     ["Juja Stage", "Githurai 45", "Kasarani Stage", "Muthaiga Stage", "Afya Centre CBD"]},
    {"ruaka-westlands", ["Ruaka Stage", "Waiyaki Way Stage", "Westlands Stage"]},
    {"kikuyu-cbd",
     ["Kikuyu Stage", "Kangemi Stage", "Waiyaki Way Stage", "Westlands Stage", "Afya Centre CBD"]},
    {"karen-cbd", ["Karen Stage", "South B Stage", "Nyayo Stadium", "Railways Stage CBD"]},
    {"rongai-cbd", ["Rongai Stage", "Nyayo Stadium", "Railways Stage CBD"]},
    {"mlolongo-cbd", ["Mlolongo Stage", "Nyayo Stadium", "Railways Stage CBD"]},
    {"southb-westlands", ["South B Stage", "Nyayo Stadium", "Westlands Stage"]}
  ]

  def up do
    create_stage_registry()
    create_route_catalog()
    link_trips_to_catalog()
    enforce_driving_relations()
    enforce_riding_relations()
  end

  def down do
    execute("DROP TRIGGER IF EXISTS bookings_enforce_riding_relations ON bookings")
    execute("DROP TRIGGER IF EXISTS trips_enforce_driving_relations ON trips")
    execute("DROP TRIGGER IF EXISTS trips_sync_route_relations ON trips")

    execute("DROP FUNCTION IF EXISTS bookings_enforce_riding_relations()")
    execute("DROP FUNCTION IF EXISTS trips_enforce_driving_relations()")
    execute("DROP FUNCTION IF EXISTS trips_sync_route_relations()")

    execute("DROP INDEX IF EXISTS trips_origin_stage_id_index")
    execute("DROP INDEX IF EXISTS trips_destination_stage_id_index")
    execute("DROP INDEX IF EXISTS trips_route_id_index")
    execute("DROP INDEX IF EXISTS trips_vehicle_id_index")

    execute("ALTER TABLE trips DROP COLUMN IF EXISTS route_id")
    execute("ALTER TABLE trips DROP COLUMN IF EXISTS destination_stage_id")
    execute("ALTER TABLE trips DROP COLUMN IF EXISTS origin_stage_id")

    drop table(:routes)
    drop table(:stages)
  end

  # ---------------------------------------------------------------------------
  # Stage + Route reference data (seeded once from RouteCatalog)
  # ---------------------------------------------------------------------------

  defp create_stage_registry do
    create table(:stages, primary_key: false) do
      add :id, :binary_id, primary_key: true, default: fragment("gen_random_uuid()")
      add :name, :text, null: false
      add :area, :text, null: false
      add :lat, :float, null: false
      add :lng, :float, null: false

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:stages, [:name], name: :stages_name_index)

    Enum.each(@stages, fn {name, area, lat, lng} ->
      execute("""
      INSERT INTO stages (name, area, lat, lng, inserted_at, updated_at)
      VALUES ('#{name}', '#{area}', #{lat}, #{lng}, #{@utc_now}, #{@utc_now})
      ON CONFLICT (name) DO NOTHING
      """)
    end)
  end

  defp create_route_catalog do
    create table(:routes, primary_key: false) do
      add :id, :binary_id, primary_key: true, default: fragment("gen_random_uuid()")
      add :key, :text, null: false

      add :origin_stage_id, references(:stages, type: :binary_id, on_delete: :restrict),
        null: false

      add :destination_stage_id, references(:stages, type: :binary_id, on_delete: :restrict),
        null: false

      add :stage_names, {:array, :string}, null: false

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:routes, [:key], name: :routes_key_index)

    create index(:routes, [:origin_stage_id, :destination_stage_id],
             name: :routes_origin_destination_index
           )

    execute("""
    ALTER TABLE routes
    ADD CONSTRAINT routes_distinct_endpoints CHECK (origin_stage_id <> destination_stage_id)
    """)

    Enum.each(@corridors, fn {key, names} ->
      origin = hd(names)
      destination = List.last(names)
      stage_names_sql = "ARRAY[" <> Enum.map_join(names, ", ", &"'#{&1}'") <> "]::text[]"

      execute("""
      INSERT INTO routes (key, origin_stage_id, destination_stage_id, stage_names, inserted_at, updated_at)
      VALUES (
        '#{key}',
        (SELECT id FROM stages WHERE name = '#{origin}'),
        (SELECT id FROM stages WHERE name = '#{destination}'),
        #{stage_names_sql},
        #{@utc_now},
        #{@utc_now}
      )
      ON CONFLICT (key) DO NOTHING
      """)
    end)
  end

  # ---------------------------------------------------------------------------
  # Link trips (Driving listings) to the Stage/Route catalog
  # ---------------------------------------------------------------------------

  defp link_trips_to_catalog do
    execute("ALTER TABLE trips ADD COLUMN origin_stage_id uuid REFERENCES stages(id)")
    execute("ALTER TABLE trips ADD COLUMN destination_stage_id uuid REFERENCES stages(id)")
    execute("ALTER TABLE trips ADD COLUMN route_id uuid REFERENCES routes(id)")

    execute("""
    UPDATE trips t SET origin_stage_id = s.id FROM stages s WHERE s.name = t.origin_name
    """)

    execute("""
    UPDATE trips t SET destination_stage_id = s.id FROM stages s WHERE s.name = t.destination_name
    """)

    execute("""
    UPDATE trips t SET route_id = r.id FROM routes r
    WHERE
      (r.origin_stage_id = t.origin_stage_id AND r.destination_stage_id = t.destination_stage_id)
      OR
      (r.origin_stage_id = t.destination_stage_id AND r.destination_stage_id = t.origin_stage_id)
    """)

    create index(:trips, [:origin_stage_id], name: :trips_origin_stage_id_index)
    create index(:trips, [:destination_stage_id], name: :trips_destination_stage_id_index)
    create index(:trips, [:route_id], name: :trips_route_id_index)
    create index(:trips, [:vehicle_id], name: :trips_vehicle_id_index)

    execute("""
    CREATE OR REPLACE FUNCTION trips_sync_route_relations() RETURNS trigger AS $$
    DECLARE
      origin_stage uuid;
      destination_stage uuid;
      matched_route uuid;
    BEGIN
      SELECT id INTO origin_stage FROM stages WHERE name = NEW.origin_name;

      IF origin_stage IS NULL THEN
        RAISE EXCEPTION
          'unknown origin stage "%": add it to RouteCatalog.stages and the stages table first',
          NEW.origin_name;
      END IF;

      SELECT id INTO destination_stage FROM stages WHERE name = NEW.destination_name;

      IF destination_stage IS NULL THEN
        RAISE EXCEPTION
          'unknown destination stage "%": add it to RouteCatalog.stages and the stages table first',
          NEW.destination_name;
      END IF;

      IF origin_stage = destination_stage THEN
        RAISE EXCEPTION 'a trip cannot start and end at the same stage';
      END IF;

      SELECT id INTO matched_route FROM routes
      WHERE
        (origin_stage_id = origin_stage AND destination_stage_id = destination_stage)
        OR
        (origin_stage_id = destination_stage AND destination_stage_id = origin_stage)
      LIMIT 1;

      NEW.origin_stage_id := origin_stage;
      NEW.destination_stage_id := destination_stage;
      -- NULL for admin-created pairs outside the catalogued corridors.
      NEW.route_id := matched_route;

      RETURN NEW;
    END;
    $$ LANGUAGE plpgsql;
    """)

    execute("""
    CREATE TRIGGER trips_sync_route_relations
    BEFORE INSERT OR UPDATE OF origin_name, destination_name ON trips
    FOR EACH ROW EXECUTE FUNCTION trips_sync_route_relations()
    """)
  end

  # ---------------------------------------------------------------------------
  # Driving relations: a trip is a driver + that driver's own vehicle
  # ---------------------------------------------------------------------------

  defp enforce_driving_relations do
    execute("""
    CREATE OR REPLACE FUNCTION trips_enforce_driving_relations() RETURNS trigger AS $$
    DECLARE
      vehicle_driver uuid;
    BEGIN
      SELECT driver_id INTO vehicle_driver FROM vehicles WHERE id = NEW.vehicle_id;

      IF vehicle_driver IS NULL THEN
        RAISE EXCEPTION 'trip vehicle % does not exist', NEW.vehicle_id;
      END IF;

      IF vehicle_driver <> NEW.driver_id THEN
        RAISE EXCEPTION
          'trip driver % does not own vehicle % (owned by %)',
          NEW.driver_id, NEW.vehicle_id, vehicle_driver;
      END IF;

      IF NEW.open_seat_positions IS NULL OR cardinality(NEW.open_seat_positions) = 0 THEN
        RAISE EXCEPTION 'a trip must publish at least one open seat position';
      END IF;

      IF NEW.total_seats IS DISTINCT FROM cardinality(NEW.open_seat_positions) THEN
        RAISE EXCEPTION 'total_seats must equal the number of open seat positions';
      END IF;

      IF NEW.available_seats < 0 OR NEW.available_seats > NEW.total_seats THEN
        RAISE EXCEPTION 'available_seats must be between 0 and total_seats';
      END IF;

      RETURN NEW;
    END;
    $$ LANGUAGE plpgsql;
    """)

    execute("""
    CREATE TRIGGER trips_enforce_driving_relations
    BEFORE INSERT OR UPDATE OF driver_id, vehicle_id, open_seat_positions, total_seats,
      available_seats
    ON trips
    FOR EACH ROW EXECUTE FUNCTION trips_enforce_driving_relations()
    """)
  end

  # ---------------------------------------------------------------------------
  # Riding relations: a booking is a traveler (not the driver) on a trip
  # ---------------------------------------------------------------------------

  defp enforce_riding_relations do
    execute("""
    CREATE OR REPLACE FUNCTION bookings_enforce_riding_relations() RETURNS trigger AS $$
    DECLARE
      trip_driver uuid;
    BEGIN
      SELECT driver_id INTO trip_driver FROM trips WHERE id = NEW.trip_id;

      IF trip_driver IS NULL THEN
        RAISE EXCEPTION 'booking trip % does not exist', NEW.trip_id;
      END IF;

      IF trip_driver = NEW.traveler_id THEN
        RAISE EXCEPTION 'a driver cannot book a seat on their own trip';
      END IF;

      IF NEW.seats_booked IS NULL OR NEW.seats_booked < 1 OR NEW.seats_booked > 4 THEN
        RAISE EXCEPTION 'seats_booked must be between 1 and 4';
      END IF;

      IF NEW.selected_seats IS NOT NULL
         AND cardinality(NEW.selected_seats) > 0
         AND cardinality(NEW.selected_seats) <> NEW.seats_booked THEN
        RAISE EXCEPTION 'selected_seats count must equal seats_booked';
      END IF;

      RETURN NEW;
    END;
    $$ LANGUAGE plpgsql;
    """)

    execute("""
    CREATE TRIGGER bookings_enforce_riding_relations
    BEFORE INSERT OR UPDATE OF trip_id, traveler_id, seats_booked, selected_seats ON bookings
    FOR EACH ROW EXECUTE FUNCTION bookings_enforce_riding_relations()
    """)
  end
end
