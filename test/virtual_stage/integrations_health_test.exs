defmodule VirtualStage.Integrations.HealthTest do
  use VirtualStage.DataCase, async: true

  alias VirtualStage.Integrations.Health

  test "missing AI credentials return a not-working result" do
    result = Health.test(:ai)

    assert result.status == :not_working
    assert result.message =~ "No AI API key"
    assert is_integer(result.latency_ms)
  end

  test "unknown providers are rejected safely" do
    assert Health.test(:not_a_provider).status == :not_working
  end

  test "Smile ID without a partner ID is reported as not working" do
    result = Health.test(:kyc)

    assert result.status == :not_working
    assert result.message =~ "Smile ID"
  end
end
