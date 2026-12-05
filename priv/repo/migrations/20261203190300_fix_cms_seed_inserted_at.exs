defmodule VirtualStage.Repo.Migrations.FixCmsSeedInsertedAt do
  use Ecto.Migration

  @moduledoc """
  One-off correction for databases where `20261203190200` ran before its
  `+ interval '1 hour'` guard was added: the first UPDATE converted
  `inserted_at`/`updated_at` correctly, then the second UPDATE matched the same
  rows again and shifted `inserted_at` one extra session-zone step (3 h on this
  machine), leaving `inserted_at` *earlier* than the (correct) `updated_at`.

  The CMS seed rows are created unedited (`inserted_at = updated_at`), so the
  safe correction is to restore `inserted_at` from the still-correct
  `updated_at` for rows where the extra shift happened. Fresh databases have
  `inserted_at = updated_at` and are untouched by this no-op migration.
  """

  def up do
    execute("""
    UPDATE cms_contents
    SET inserted_at = updated_at
    WHERE inserted_at < updated_at
    """)
  end

  def down do
    :ok
  end
end
