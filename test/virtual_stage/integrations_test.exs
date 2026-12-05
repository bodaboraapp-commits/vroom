defmodule VirtualStage.IntegrationsTest do
  use VirtualStage.DataCase, async: false

  alias VirtualStage.Integrations

  test "saves sandbox and production keys encrypted and switches the active environment" do
    assert {:ok, _setting} =
             Integrations.update_integration_setting(:google_maps, %{
               "active_environment" => "sandbox",
               "sandbox_key" => "sandbox-key-123",
               "production_key" => "production-key-456"
             })

    status = Integrations.key_status(:google_maps)
    assert status.sandbox
    assert status.production
    assert status.active == :sandbox

    assert Integrations.active_environment(:google_maps) == :sandbox
    assert Integrations.google_maps_api_key() == "sandbox-key-123"

    setting = Integrations.get_integration_setting(:google_maps)
    refute setting.sandbox_key_encrypted == "sandbox-key-123"
    refute setting.production_key_encrypted == "production-key-456"

    assert {:ok, _setting} = Integrations.activate_environment(:google_maps, "production")
    assert Integrations.active_environment(:google_maps) == :production
    assert Integrations.google_maps_api_key() == "production-key-456"

    # Blank keys on later saves must keep the existing credentials.
    assert {:ok, _setting} =
             Integrations.update_integration_setting(:google_maps, %{
               "sandbox_key" => "",
               "production_key" => ""
             })

    assert Integrations.google_maps_api_key() == "production-key-456"
  end

  test "AI config uses the active environment's key, base URL and model" do
    assert {:ok, _setting} =
             Integrations.update_integration_setting(:ai, %{
               "sandbox_key" => "unused-sandbox-key",
               "production_key" => "production-ai-key",
               "production_base_url" => "https://prod.example/v1",
               "production_model" => "production-model",
               "production_vendor" => "openai"
             })

    # AI has no sandbox mode; it always reads the production configuration.
    assert Integrations.active_environment(:ai) == :production
    config = Integrations.ai_config()
    assert config[:api_key] == "production-ai-key"
    assert config[:base_url] == "https://prod.example/v1"
    assert config[:model] == "production-model"
    assert config[:vendor] == "openai"
  end

  test "M-Pesa uses the active environment's Daraja credentials" do
    assert {:ok, _setting} =
             Integrations.update_integration_setting(:payments, %{
               "sandbox_key" => "sandbox-consumer-key",
               "sandbox_secret" => "sandbox-secret",
               "sandbox_passkey" => "sandbox-passkey",
               "sandbox_shortcode" => "174379",
               "sandbox_party_b" => "174379",
               "sandbox_transaction_type" => "CustomerPayBillOnline",
               "sandbox_base_url" => "https://sandbox.safaricom.co.ke",
               "sandbox_callback_url" => "https://example.com/webhooks/mpesa",
               "production_key" => "production-consumer-key",
               "production_secret" => "production-secret",
               "production_passkey" => "production-passkey",
               "production_shortcode" => "7084729",
               "production_party_b" => "5145977",
               "production_transaction_type" => "CustomerBuyGoodsOnline",
               "production_base_url" => "https://api.safaricom.co.ke",
               "production_callback_url" => "https://example.com/webhooks/mpesa"
             })

    config = Integrations.payment_config()
    assert Integrations.payment_configured?()
    assert Integrations.payment_key_status().sandbox
    assert Integrations.payment_sandbox?()
    assert config.environment == :sandbox
    assert config.consumer_key == "sandbox-consumer-key"
    assert config.consumer_secret == "sandbox-secret"
    assert config.passkey == "sandbox-passkey"
    assert config.shortcode == "174379"
    assert config.party_b == "174379"
    assert config.transaction_type == "CustomerPayBillOnline"

    assert {:ok, _setting} = Integrations.activate_environment(:payments, "production")
    config = Integrations.payment_config()
    refute Integrations.payment_sandbox?()
    assert config.environment == :production
    assert config.consumer_key == "production-consumer-key"
    assert config.shortcode == "7084729"
    assert config.party_b == "5145977"
    assert config.transaction_type == "CustomerBuyGoodsOnline"
  end
end
