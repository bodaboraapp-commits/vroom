defmodule VirtualStage.Repo.Migrations.EnforceDriverOwnedSupplyAndDbCatalog do
  use Ecto.Migration

  @moduledoc """
  Enforces two platform rules at the database level:

    1. **Supply must belong to a driver.** A vehicle or trip can only be owned by
       an account with `role = 'user'` — admin accounts can operate the console
       but cannot be listed as drivers in the marketplace.
    2. **Strict DB-hosted route catalog.** The corridor safe-landmark copy now
       lives in the `routes` table (`safe_landmarks`) instead of Elixir module
       constants, so all stage/route data is read from the database.
  """

  # corridor key => safe landmark labels (moved from RouteCatalog.@safe_landmarks)
  @safe_landmarks %{
    "ruiru-cbd" => [
      "Shell petrol station forecourt, Ruiru",
      "Kahawa Wendani footbridge (well lit)",
      "Kasarani Stadium security post"
    ],
    "juja-cbd" => [
      "JKUAT main gate",
      "Githurai 45 pedestrian bridge",
      "Kasarani Stadium security post"
    ],
    "ruaka-westlands" => [
      "Ruaka Two Rivers mall pickup bay",
      "Waiyaki Way ABC Place forecourt"
    ],
    "kikuyu-cbd" => [
      "Kikuyu stage shed",
      "Kangemi Shell forecourt",
      "Westlands Sarit Centre bay"
    ],
    "karen-cbd" => [
      "Karen Hub mall bay",
      "South B Capital Centre forecourt",
      "Nyayo Stadium gate"
    ],
    "rongai-cbd" => ["Rongai Tuskys bay", "Nyayo Stadium gate"],
    "mlolongo-cbd" => ["Mlolongo stage shed", "Nyayo Stadium gate"],
    "southb-westlands" => [
      "South B Capital Centre forecourt",
      "Nyayo Stadium gate",
      "Westlands Sarit Centre bay"
    ]
  }

  def up do
    execute("""
    ALTER TABLE routes
    ADD COLUMN safe_landmarks text[] NOT NULL DEFAULT '{}'
    """)

    Enum.each(@safe_landmarks, fn {key, landmarks} ->
      values = "ARRAY[" <> Enum.map_join(landmarks, ", ", &"'#{escape(&1)}'") <> "]::text[]"

      execute("""
      UPDATE routes SET safe_landmarks = #{values} WHERE key = '#{key}'
      """)
    end)

    execute("""
    CREATE OR REPLACE FUNCTION supply_enforce_driver_role() RETURNS trigger AS $$
    DECLARE
      account_role text;
    BEGIN
      SELECT role INTO account_role FROM users WHERE id = NEW.driver_id;

      IF account_role IS NULL THEN
        RAISE EXCEPTION 'driver account % does not exist', NEW.driver_id;
      END IF;

      IF account_role <> 'user' THEN
        RAISE EXCEPTION
          '% must be owned by a driver account (role user); account % has role %',
          TG_TABLE_NAME, NEW.driver_id, account_role;
      END IF;

      RETURN NEW;
    END;
    $$ LANGUAGE plpgsql;
    """)

    execute("""
    CREATE TRIGGER vehicles_enforce_driver_role
    BEFORE INSERT OR UPDATE OF driver_id ON vehicles
    FOR EACH ROW EXECUTE FUNCTION supply_enforce_driver_role()
    """)

    execute("""
    CREATE TRIGGER trips_enforce_driver_role
    BEFORE INSERT OR UPDATE OF driver_id ON trips
    FOR EACH ROW EXECUTE FUNCTION supply_enforce_driver_role()
    """)
  end

  def down do
    execute("DROP TRIGGER IF EXISTS trips_enforce_driver_role ON trips")
    execute("DROP TRIGGER IF EXISTS vehicles_enforce_driver_role ON vehicles")
    execute("DROP FUNCTION IF EXISTS supply_enforce_driver_role()")
    execute("ALTER TABLE routes DROP COLUMN IF EXISTS safe_landmarks")
  end

  defp escape(value), do: String.replace(value, "'", "''")
end
