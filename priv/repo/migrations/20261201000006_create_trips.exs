defmodule VirtualStage.Repo.Migrations.CreateTrips do
  use Ecto.Migration

  def up do
    execute("""
    CREATE TABLE trips (
      id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
      driver_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      vehicle_id UUID NOT NULL REFERENCES vehicles(id),
      origin_name TEXT NOT NULL,
      origin_point GEOGRAPHY(Point, 4326) NOT NULL,
      destination_name TEXT NOT NULL,
      destination_point GEOGRAPHY(Point, 4326) NOT NULL,
      route_polyline GEOGRAPHY(LineString, 4326) NOT NULL,
      departure_time TIMESTAMPTZ NOT NULL,
      fuel_share_price_kes NUMERIC(10,2) NOT NULL,
      total_seats INT NOT NULL,
      available_seats INT NOT NULL,
      open_seat_positions TEXT[] NOT NULL DEFAULT ARRAY['front_left', 'rear_right', 'rear_left'],
      women_only BOOLEAN NOT NULL DEFAULT FALSE,
      current_lat DOUBLE PRECISION,
      current_lng DOUBLE PRECISION,
      status TEXT NOT NULL DEFAULT 'open'
        CHECK (status IN ('open', 'full', 'in_progress', 'completed', 'cancelled')),
      inserted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    )
    """)

    execute "CREATE INDEX trips_route_polyline_gist ON trips USING GIST (route_polyline)"
    execute "CREATE INDEX trips_origin_point_gist ON trips USING GIST (origin_point)"
    execute "CREATE INDEX trips_destination_point_gist ON trips USING GIST (destination_point)"
    execute "CREATE INDEX trips_driver_id_index ON trips (driver_id)"
    execute "CREATE INDEX trips_status_departure_index ON trips (status, departure_time)"
  end

  def down do
    execute "DROP TABLE trips"
  end
end
