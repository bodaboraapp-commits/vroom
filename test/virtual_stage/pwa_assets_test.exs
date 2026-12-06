defmodule VirtualStage.PwaAssetsTest do
  use ExUnit.Case, async: true

  @manifest_path Path.expand("../../priv/static/manifest.json", __DIR__)
  @sw_path Path.expand("../../priv/static/sw.js", __DIR__)
  @offline_path Path.expand("../../priv/static/offline.html", __DIR__)
  @environment_path Path.expand("../../assets/js/pwa_environment.js", __DIR__)
  @css_path Path.expand("../../assets/css/app.css", __DIR__)

  test "manifest installs the full app at the root with safe launch behavior" do
    manifest = @manifest_path |> File.read!() |> Jason.decode!()

    assert manifest["scope"] == "/"
    assert manifest["start_url"] == "/"
    assert manifest["display"] == "standalone"
    assert manifest["launch_handler"] == %{"client_mode" => "navigate-existing"}
    assert manifest["handle_links"] == "preferred"
    assert Enum.any?(manifest["icons"], &(&1["purpose"] == "maskable"))
  end

  test "service worker precaches a small public shell and never PII routes" do
    sw = File.read!(@sw_path)

    assert sw =~ ~s(CACHE_VERSION = "virtual-stage-v8")
    assert sw =~ ~s(PUBLIC_NAV_PREFIXES)
    assert sw =~ ~s("/verifications")
    assert sw =~ ~s("/driver-photo")
    assert sw =~ ~s("/offline.html")
    refute sw =~ ~s("/rides/")
    refute sw =~ ~s("/wallet")
  end

  test "offline page is branded, retryable and free of cached ride data" do
    offline = File.read!(@offline_path)

    assert offline =~ "Vroom"
    assert offline =~ "You're offline"
    assert offline =~ "Try again"
    refute offline =~ "handshake PIN is"
  end

  test "network and device hints exist for low-bandwidth and low-spec phones" do
    environment = File.read!(@environment_path)
    css = File.read!(@css_path)

    assert environment =~ "saveData"
    assert environment =~ "effectiveType"
    assert environment =~ "deviceMemory"
    assert environment =~ "hardwareConcurrency"
    assert css =~ ~s(html[data-device="low-end"])
    assert css =~ ~s(html[data-network="slow"])
    assert css =~ "pwa-connection-banner"
  end
end
