defmodule VirtualStage.Repo.Migrations.UpdateCmsMarketingCopy do
  use Ecto.Migration

  @moduledoc """
  Keeps the editable CMS copy in sync with the current Vroom marketing copy:
  the support email moved to `hi@vroom.com` and the footer blurb was rewritten
  for the “splitting fuel fees” positioning.

  These are the values the public landing page renders (the template fallbacks
  only apply when a CMS row is missing), so without this the live footer would
  keep showing the old `support@virtualstage.co.ke` copy.
  """

  @footer_blurb "A high-trust commuter platform for splitting fuel fees on the routes you already use. Verified drivers, a 4-digit handshake and zero-escrow Lipa na Pochi payments direct to the driver."

  def up do
    execute("""
    UPDATE cms_contents
    SET value = 'hi@vroom.com', updated_at = (NOW() AT TIME ZONE 'UTC')
    WHERE key = 'support_email'
    """)

    execute("""
    UPDATE cms_contents
    SET value = '#{@footer_blurb}', updated_at = (NOW() AT TIME ZONE 'UTC')
    WHERE key = 'footer_blurb'
    """)
  end

  def down do
    :ok
  end
end
