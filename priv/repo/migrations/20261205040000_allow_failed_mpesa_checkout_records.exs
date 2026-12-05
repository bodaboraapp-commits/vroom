defmodule VirtualStage.Repo.Migrations.AllowFailedMpesaCheckoutRecords do
  use Ecto.Migration

  @moduledoc """
  A failed Daraja STK push has no `CheckoutRequestID` (Daraja returns
  `requestId`/`errorCode`/`errorMessage` instead), so the audit row for a failed
  initiation must be insertable without a checkout id. Successful/pending
  requests still carry one and remain unique.
  """

  def up do
    execute("ALTER TABLE mpesa_checkout_requests ALTER COLUMN checkout_request_id DROP NOT NULL")
  end

  def down do
    execute("DELETE FROM mpesa_checkout_requests WHERE checkout_request_id IS NULL")

    execute("ALTER TABLE mpesa_checkout_requests ALTER COLUMN checkout_request_id SET NOT NULL")
  end
end
