defmodule VirtualStage.Repo.Migrations.RelaxTripSeatInvariant do
  use Ecto.Migration

  @moduledoc """
  R3/R4 need seat accountability that can be *temporarily* lower than capacity:
  an accepted match removes its seats from `open_seat_positions` while
  `total_seats` stays as the vehicle capacity, and cancelling an accepted match
  puts them back again.

  The old DB invariant (`total_seats = cardinality(open_seat_positions)`) made
  that impossible, so reopening seats on cancellation raised an exception.
  The invariant becomes:

    * `total_seats >= cardinality(open_seat_positions)` (capacity never exceeded)
    * `available_seats = cardinality(open_seat_positions)` (availability is real)
  """

  def up do
    execute """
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

      IF NEW.total_seats IS DISTINCT FROM NULL
         AND cardinality(NEW.open_seat_positions) > NEW.total_seats THEN
        RAISE EXCEPTION
          'open seat positions (%) cannot exceed total_seats (%)',
          cardinality(NEW.open_seat_positions), NEW.total_seats;
      END IF;

      IF NEW.available_seats < 0
         OR NEW.available_seats > NEW.total_seats
         OR NEW.available_seats IS DISTINCT FROM cardinality(NEW.open_seat_positions) THEN
        RAISE EXCEPTION
          'available_seats (%) must equal the number of open seat positions (%)',
          NEW.available_seats, cardinality(NEW.open_seat_positions);
      END IF;

      RETURN NEW;
    END;
    $$ LANGUAGE plpgsql;
    """
  end

  def down do
    execute """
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
    """
  end
end
