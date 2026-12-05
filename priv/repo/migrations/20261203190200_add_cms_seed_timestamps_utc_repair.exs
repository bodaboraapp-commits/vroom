defmodule VirtualStage.Repo.Migrations.AddCmsSeedTimestampsUtcRepair do
  use Ecto.Migration

  @moduledoc """
  Repairs the CMS seed timestamps written by `20261203190000` before its
  `NOW() AT TIME ZONE 'UTC'` fix. The first version inserted `NOW()`
  (`timestamptz`) into the naive `timestamp` `inserted_at`/`updated_at`
  columns, so PostgreSQL converted through the server session zone
  (Africa/Nairobi here) and the seeded copy appeared three hours in the future
  when read as Ecto `:utc_datetime_usec` values (e.g. “last updated” in the
  admin CMS).

  Rows seeded by the broken version are the only rows whose naive `inserted_at`
  is more than an hour later than the migration's own UTC
  `schema_migrations.inserted_at` (the session-zone skew is 1–14 hours). Rows
  edited later in the CMS got a correct UTC `updated_at` from Ecto, so their
  `updated_at` is left alone; unedited rows (`inserted_at = updated_at`) get
  both values converted with the same session-zone reversal. Fresh databases
  seeded by the fixed migration are a no-op here, and the `+ interval '1 hour'`
  margin also keeps this migration idempotent if it is ever replayed.
  """

  @migrated_version 20_261_203_190_000

  def up do
    execute("""
    UPDATE cms_contents
    SET inserted_at =
          (inserted_at AT TIME ZONE current_setting('TimeZone')) AT TIME ZONE 'UTC',
        updated_at =
          (updated_at AT TIME ZONE current_setting('TimeZone')) AT TIME ZONE 'UTC'
    WHERE inserted_at = updated_at
      AND inserted_at > (
        SELECT inserted_at + interval '1 hour'
        FROM schema_migrations
        WHERE version = #{@migrated_version}
      )
    """)

    execute("""
    UPDATE cms_contents
    SET inserted_at =
          (inserted_at AT TIME ZONE current_setting('TimeZone')) AT TIME ZONE 'UTC'
    WHERE inserted_at > (
      SELECT inserted_at + interval '1 hour'
      FROM schema_migrations
      WHERE version = #{@migrated_version}
    )
    """)
  end

  def down do
    :ok
  end
end
