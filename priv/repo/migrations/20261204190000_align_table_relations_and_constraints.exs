defmodule VirtualStage.Repo.Migrations.AlignTableRelationsAndConstraints do
  use Ecto.Migration

  @moduledoc """
  Cross-table integrity pass — makes every relation in the app schema real at the
  database level and keeps the rows that reference each other consistent.

  Covered relations:
    * Config singletons: `platform_settings` must be row id 1, `firebase_settings`
      must be a single row.
    * Domain checks that mirror Ecto changesets: vehicle seat range, trip price,
      review rating, required booking points, required stage links on trips.
    * Demand-side catalog links: `route_alerts` now references the same
      `stages`/`routes` catalog as `trips` (trigger keeps the legacy name strings
      and the FKs in sync).
    * Booking participants: reviews, chat messages, wallet ledger rows and
      M-Pesa checkout rows that point at a booking must belong to one of that
      booking's participants (traveler or the trip's driver).
    * FK policies: deleting a booking keeps money/audit rows
      (`wallet_transactions.booking_id` → SET NULL); deleting an M-Pesa request
      clears the booking's checkout reference; chat messages die with the user.
    * Supporting indexes for every FK used by list/detail queries.
  """

  def up do
    singleton_config()
    domain_checks()
    route_alert_catalog_links()
    foreign_key_policies()
    participant_triggers()
    foreign_key_indexes()
  end

  def down do
    execute(
      "DROP TRIGGER IF EXISTS mpesa_checkout_requests_enforce_participant ON mpesa_checkout_requests"
    )

    execute(
      "DROP TRIGGER IF EXISTS wallet_transactions_enforce_participant ON wallet_transactions"
    )

    execute("DROP TRIGGER IF EXISTS messages_enforce_participant ON messages")
    execute("DROP TRIGGER IF EXISTS reviews_enforce_participants ON reviews")

    execute("DROP FUNCTION IF EXISTS mpesa_checkout_requests_enforce_participant()")
    execute("DROP FUNCTION IF EXISTS wallet_transactions_enforce_participant()")
    execute("DROP FUNCTION IF EXISTS messages_enforce_participant()")
    execute("DROP FUNCTION IF EXISTS reviews_enforce_participants()")

    execute("DROP INDEX IF EXISTS messages_sender_id_index")
    execute("DROP INDEX IF EXISTS wallet_transactions_booking_id_index")
    execute("DROP INDEX IF EXISTS mpesa_checkout_requests_booking_id_index")

    execute("ALTER TABLE messages DROP CONSTRAINT IF EXISTS messages_sender_id_fkey")

    execute(
      "ALTER TABLE messages ADD CONSTRAINT messages_sender_id_fkey FOREIGN KEY (sender_id) REFERENCES users(id)"
    )

    execute(
      "ALTER TABLE wallet_transactions DROP CONSTRAINT IF EXISTS wallet_transactions_booking_id_fkey"
    )

    execute(
      "ALTER TABLE wallet_transactions ADD CONSTRAINT wallet_transactions_booking_id_fkey FOREIGN KEY (booking_id) REFERENCES bookings(id)"
    )

    execute(
      "ALTER TABLE bookings DROP CONSTRAINT IF EXISTS bookings_mpesa_checkout_request_id_fkey"
    )

    execute("DROP TRIGGER IF EXISTS route_alerts_sync_route_relations ON route_alerts")
    execute("DROP FUNCTION IF EXISTS route_alerts_sync_route_relations()")
    execute("DROP INDEX IF EXISTS route_alerts_origin_stage_id_index")
    execute("DROP INDEX IF EXISTS route_alerts_destination_stage_id_index")
    execute("DROP INDEX IF EXISTS route_alerts_route_id_index")
    execute("ALTER TABLE route_alerts DROP COLUMN IF EXISTS route_id")
    execute("ALTER TABLE route_alerts DROP COLUMN IF EXISTS destination_stage_id")
    execute("ALTER TABLE route_alerts DROP COLUMN IF EXISTS origin_stage_id")

    execute("ALTER TABLE trips ALTER COLUMN destination_stage_id DROP NOT NULL")
    execute("ALTER TABLE trips ALTER COLUMN origin_stage_id DROP NOT NULL")
    execute("ALTER TABLE bookings ALTER COLUMN dropoff_point DROP NOT NULL")
    execute("ALTER TABLE bookings ALTER COLUMN pickup_point DROP NOT NULL")

    execute("ALTER TABLE reviews DROP CONSTRAINT IF EXISTS reviews_rating_range")
    execute("ALTER TABLE trips DROP CONSTRAINT IF EXISTS trips_fuel_share_non_negative")
    execute("ALTER TABLE vehicles DROP CONSTRAINT IF EXISTS vehicles_seat_range")
    execute("ALTER TABLE platform_settings DROP CONSTRAINT IF EXISTS platform_settings_singleton")
    execute("DROP INDEX IF EXISTS firebase_settings_singleton_index")
  end

  # ---------------------------------------------------------------------------
  # One-row configuration tables
  # ---------------------------------------------------------------------------

  defp singleton_config do
    execute("""
    ALTER TABLE platform_settings
    ADD CONSTRAINT platform_settings_singleton CHECK (id = 1)
    """)

    execute("""
    CREATE UNIQUE INDEX firebase_settings_singleton_index ON firebase_settings ((true))
    """)
  end

  # ---------------------------------------------------------------------------
  # Domain constraints mirroring the Ecto changesets
  # ---------------------------------------------------------------------------

  defp domain_checks do
    execute("""
    ALTER TABLE vehicles
    ADD CONSTRAINT vehicles_seat_range CHECK (max_seats BETWEEN 1 AND 7)
    """)

    execute("""
    ALTER TABLE trips
    ADD CONSTRAINT trips_fuel_share_non_negative CHECK (fuel_share_price_kes >= 0)
    """)

    execute("""
    ALTER TABLE reviews
    ADD CONSTRAINT reviews_rating_range CHECK (rating BETWEEN 1 AND 5)
    """)

    execute("ALTER TABLE bookings ALTER COLUMN pickup_point SET NOT NULL")
    execute("ALTER TABLE bookings ALTER COLUMN dropoff_point SET NOT NULL")

    # The trips trigger fills these from the legacy name strings on every write,
    # so from now on a trip cannot exist without its Stage references.
    execute("ALTER TABLE trips ALTER COLUMN origin_stage_id SET NOT NULL")
    execute("ALTER TABLE trips ALTER COLUMN destination_stage_id SET NOT NULL")
  end

  # ---------------------------------------------------------------------------
  # Route alerts (demand side) reference the same Stage/Route catalog as trips
  # ---------------------------------------------------------------------------

  defp route_alert_catalog_links do
    execute("ALTER TABLE route_alerts ADD COLUMN origin_stage_id uuid REFERENCES stages(id)")
    execute("ALTER TABLE route_alerts ADD COLUMN destination_stage_id uuid REFERENCES stages(id)")
    execute("ALTER TABLE route_alerts ADD COLUMN route_id uuid REFERENCES routes(id)")

    execute("""
    UPDATE route_alerts a SET origin_stage_id = s.id
    FROM stages s WHERE s.name = a.origin_name
    """)

    execute("""
    UPDATE route_alerts a SET destination_stage_id = s.id
    FROM stages s WHERE s.name = a.destination_name
    """)

    execute("""
    UPDATE route_alerts a SET route_id = r.id FROM routes r
    WHERE
      (r.origin_stage_id = a.origin_stage_id AND r.destination_stage_id = a.destination_stage_id)
      OR
      (r.origin_stage_id = a.destination_stage_id AND r.destination_stage_id = a.origin_stage_id)
    """)

    execute("ALTER TABLE route_alerts ALTER COLUMN origin_stage_id SET NOT NULL")
    execute("ALTER TABLE route_alerts ALTER COLUMN destination_stage_id SET NOT NULL")

    create index(:route_alerts, [:origin_stage_id], name: :route_alerts_origin_stage_id_index)

    create index(:route_alerts, [:destination_stage_id],
             name: :route_alerts_destination_stage_id_index
           )

    create index(:route_alerts, [:route_id], name: :route_alerts_route_id_index)

    execute("""
    CREATE OR REPLACE FUNCTION route_alerts_sync_route_relations() RETURNS trigger AS $$
    DECLARE
      origin_stage uuid;
      destination_stage uuid;
      matched_route uuid;
    BEGIN
      SELECT id INTO origin_stage FROM stages WHERE name = NEW.origin_name;

      IF origin_stage IS NULL THEN
        RAISE EXCEPTION
          'unknown route alert origin stage "%": add it to RouteCatalog.stages first',
          NEW.origin_name;
      END IF;

      SELECT id INTO destination_stage FROM stages WHERE name = NEW.destination_name;

      IF destination_stage IS NULL THEN
        RAISE EXCEPTION
          'unknown route alert destination stage "%": add it to RouteCatalog.stages first',
          NEW.destination_name;
      END IF;

      IF origin_stage = destination_stage THEN
        RAISE EXCEPTION 'a route alert cannot start and end at the same stage';
      END IF;

      SELECT id INTO matched_route FROM routes
      WHERE
        (origin_stage_id = origin_stage AND destination_stage_id = destination_stage)
        OR
        (origin_stage_id = destination_stage AND destination_stage_id = origin_stage)
      LIMIT 1;

      NEW.origin_stage_id := origin_stage;
      NEW.destination_stage_id := destination_stage;
      NEW.route_id := matched_route;

      RETURN NEW;
    END;
    $$ LANGUAGE plpgsql;
    """)

    execute("""
    CREATE TRIGGER route_alerts_sync_route_relations
    BEFORE INSERT OR UPDATE OF origin_name, destination_name ON route_alerts
    FOR EACH ROW EXECUTE FUNCTION route_alerts_sync_route_relations()
    """)
  end

  # ---------------------------------------------------------------------------
  # Foreign-key policies that match the product rules
  # ---------------------------------------------------------------------------

  defp foreign_key_policies do
    # A wallet ledger row is an audit record: keep it if the booking is removed.
    execute("""
    ALTER TABLE wallet_transactions
    DROP CONSTRAINT wallet_transactions_booking_id_fkey
    """)

    execute("""
    ALTER TABLE wallet_transactions
    ADD CONSTRAINT wallet_transactions_booking_id_fkey
    FOREIGN KEY (booking_id) REFERENCES bookings(id) ON DELETE SET NULL
    """)

    # A booking's M-Pesa reference must be a real Daraja checkout; clearing the
    # request clears the reference instead of blocking the delete.
    execute("""
    ALTER TABLE bookings
    ADD CONSTRAINT bookings_mpesa_checkout_request_id_fkey
    FOREIGN KEY (mpesa_checkout_request_id)
    REFERENCES mpesa_checkout_requests(checkout_request_id)
    ON DELETE SET NULL
    """)

    # Chat messages belong to the user; deleting the account removes their chat.
    execute("ALTER TABLE messages DROP CONSTRAINT messages_sender_id_fkey")

    execute("""
    ALTER TABLE messages
    ADD CONSTRAINT messages_sender_id_fkey
    FOREIGN KEY (sender_id) REFERENCES users(id) ON DELETE CASCADE
    """)
  end

  # ---------------------------------------------------------------------------
  # Booking participants: only the traveler or that trip's driver may act on a
  # booking's chat/review/wallet/M-Pesa rows.
  # ---------------------------------------------------------------------------

  defp participant_triggers do
    execute("""
    CREATE OR REPLACE FUNCTION reviews_enforce_participants() RETURNS trigger AS $$
    DECLARE
      traveler uuid;
      trip_driver uuid;
    BEGIN
      SELECT b.traveler_id, t.driver_id INTO traveler, trip_driver
      FROM bookings b JOIN trips t ON t.id = b.trip_id
      WHERE b.id = NEW.booking_id;

      IF traveler IS NULL THEN
        RAISE EXCEPTION 'review booking % does not exist', NEW.booking_id;
      END IF;

      IF NEW.reviewer_id NOT IN (traveler, trip_driver) THEN
        RAISE EXCEPTION 'reviewer is not a participant of booking %', NEW.booking_id;
      END IF;

      IF NEW.reviewee_id NOT IN (traveler, trip_driver) THEN
        RAISE EXCEPTION 'reviewee is not a participant of booking %', NEW.booking_id;
      END IF;

      IF NEW.reviewer_id = NEW.reviewee_id THEN
        RAISE EXCEPTION 'reviewer and reviewee must be different people';
      END IF;

      RETURN NEW;
    END;
    $$ LANGUAGE plpgsql;
    """)

    execute("""
    CREATE TRIGGER reviews_enforce_participants
    BEFORE INSERT OR UPDATE OF booking_id, reviewer_id, reviewee_id ON reviews
    FOR EACH ROW EXECUTE FUNCTION reviews_enforce_participants()
    """)

    execute("""
    CREATE OR REPLACE FUNCTION messages_enforce_participant() RETURNS trigger AS $$
    DECLARE
      traveler uuid;
      trip_driver uuid;
    BEGIN
      SELECT b.traveler_id, t.driver_id INTO traveler, trip_driver
      FROM bookings b JOIN trips t ON t.id = b.trip_id
      WHERE b.id = NEW.booking_id;

      IF traveler IS NULL THEN
        RAISE EXCEPTION 'message booking % does not exist', NEW.booking_id;
      END IF;

      IF NEW.sender_id NOT IN (traveler, trip_driver) THEN
        RAISE EXCEPTION 'message sender is not a participant of booking %', NEW.booking_id;
      END IF;

      RETURN NEW;
    END;
    $$ LANGUAGE plpgsql;
    """)

    execute("""
    CREATE TRIGGER messages_enforce_participant
    BEFORE INSERT OR UPDATE OF booking_id, sender_id ON messages
    FOR EACH ROW EXECUTE FUNCTION messages_enforce_participant()
    """)

    execute("""
    CREATE OR REPLACE FUNCTION wallet_transactions_enforce_participant() RETURNS trigger AS $$
    DECLARE
      traveler uuid;
      trip_driver uuid;
    BEGIN
      IF NEW.booking_id IS NULL THEN
        RETURN NEW;
      END IF;

      SELECT b.traveler_id, t.driver_id INTO traveler, trip_driver
      FROM bookings b JOIN trips t ON t.id = b.trip_id
      WHERE b.id = NEW.booking_id;

      IF traveler IS NULL THEN
        RAISE EXCEPTION 'wallet transaction booking % does not exist', NEW.booking_id;
      END IF;

      IF NEW.user_id NOT IN (traveler, trip_driver) THEN
        RAISE EXCEPTION 'wallet transaction user is not a participant of booking %', NEW.booking_id;
      END IF;

      RETURN NEW;
    END;
    $$ LANGUAGE plpgsql;
    """)

    execute("""
    CREATE TRIGGER wallet_transactions_enforce_participant
    BEFORE INSERT OR UPDATE OF user_id, booking_id ON wallet_transactions
    FOR EACH ROW EXECUTE FUNCTION wallet_transactions_enforce_participant()
    """)

    execute("""
    CREATE OR REPLACE FUNCTION mpesa_checkout_requests_enforce_participant() RETURNS trigger AS $$
    DECLARE
      traveler uuid;
      trip_driver uuid;
    BEGIN
      IF NEW.booking_id IS NULL THEN
        RETURN NEW;
      END IF;

      SELECT b.traveler_id, t.driver_id INTO traveler, trip_driver
      FROM bookings b JOIN trips t ON t.id = b.trip_id
      WHERE b.id = NEW.booking_id;

      IF traveler IS NULL THEN
        RAISE EXCEPTION 'M-Pesa checkout booking % does not exist', NEW.booking_id;
      END IF;

      IF NEW.user_id NOT IN (traveler, trip_driver) THEN
        RAISE EXCEPTION 'M-Pesa checkout user is not a participant of booking %', NEW.booking_id;
      END IF;

      RETURN NEW;
    END;
    $$ LANGUAGE plpgsql;
    """)

    execute("""
    CREATE TRIGGER mpesa_checkout_requests_enforce_participant
    BEFORE INSERT OR UPDATE OF user_id, booking_id ON mpesa_checkout_requests
    FOR EACH ROW EXECUTE FUNCTION mpesa_checkout_requests_enforce_participant()
    """)
  end

  # ---------------------------------------------------------------------------
  # FK support indexes for the list/detail queries
  # ---------------------------------------------------------------------------

  defp foreign_key_indexes do
    create index(:messages, [:sender_id], name: :messages_sender_id_index)
    create index(:wallet_transactions, [:booking_id], name: :wallet_transactions_booking_id_index)

    create index(:mpesa_checkout_requests, [:booking_id],
             name: :mpesa_checkout_requests_booking_id_index
           )
  end
end
