defmodule VirtualStage.FirebaseTest do
  use VirtualStage.DataCase, async: false

  alias VirtualStage.{Crypto, Firebase, Integrations}

  test "the migration seeds the production Firebase web config" do
    config = Integrations.public_firebase_config()

    assert config.projectId == "komiuta"
    assert config.apiKey =~ "AIza"
    assert config.authDomain == "komiuta.firebaseapp.com"
    refute Map.has_key?(config, :service_account_encrypted)
  end

  test "service account JSON is encrypted before persistence" do
    json =
      Jason.encode!(%{
        "type" => "service_account",
        "project_id" => "komiuta",
        "private_key" => "super-secret-private-key"
      })

    assert {:ok, setting} =
             Integrations.update_firebase_setting(%{
               "project_id" => "komiuta",
               "web_api_key" => "AIza-test",
               "auth_domain" => "komiuta.firebaseapp.com",
               "app_id" => "1:99186909972:web:test",
               "service_account_json" => json
             })

    refute setting.service_account_encrypted == json
    refute String.contains?(setting.service_account_encrypted, "super-secret")
    assert {:ok, decrypted} = Crypto.decrypt(setting.service_account_encrypted)
    assert decrypted == json
    assert Integrations.service_account_configured?()
  end

  test "invalid or tampered Firebase tokens are rejected" do
    assert {:error, :invalid_token} = Firebase.verify_id_token("not-a-jwt")
    assert {:error, :invalid_token} = Firebase.verify_id_token("a.b.c")
  end

  test "login is disabled outside production unless explicitly overridden" do
    on_exit(fn -> Application.delete_env(:virtual_stage, :firebase_login_override) end)

    refute Firebase.login_enabled?()
    Application.put_env(:virtual_stage, :firebase_login_override, "1")
    assert Firebase.login_enabled?()
  end
end
