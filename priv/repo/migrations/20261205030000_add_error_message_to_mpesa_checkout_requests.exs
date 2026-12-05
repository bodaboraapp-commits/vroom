defmodule VirtualStage.Repo.Migrations.AddErrorMessageToMpesaCheckoutRequests do
  use Ecto.Migration

  @moduledoc """
  Persists the Daraja response for failed STK pushes so the admin/console can
  explain *why* a real Safaricom request failed instead of only seeing
  `status = failed`.

  `checkout_request_id` / `merchant_request_id` are the success fields; on an
  error Daraja returns `requestId`, `errorCode` and `errorMessage` (and sometimes
  `ResponseDescription`), which previously had nowhere to go.
  """

  def up do
    alter table(:mpesa_checkout_requests) do
      add :error_code, :string
      add :error_message, :text
      add :response_payload, :map
      add :initiated_at, :utc_datetime_usec
    end
  end

  def down do
    alter table(:mpesa_checkout_requests) do
      remove :initiated_at
      remove :response_payload
      remove :error_message
      remove :error_code
    end
  end
end
