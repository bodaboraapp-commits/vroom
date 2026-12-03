defmodule VirtualStage.CmsTest do
  use VirtualStage.DataCase, async: true

  alias VirtualStage.Cms

  test "the migration seeds the editable Vroom landing copy" do
    content = Cms.content_map()

    assert content["tagline"] == "Commuter together"
    assert content["hero_headline_1"] == "Share the road."
    assert content["hero_headline_2"] == "Split the fare."
    assert content["support_email"] == "support@virtualstage.co.ke"
    assert Map.has_key?(content, "announcement")
    assert Map.has_key?(content, "footer_blurb")
  end

  test "update_contents/1 persists known fields only" do
    assert {:ok, updated} =
             Cms.update_contents(%{
               "tagline" => "Ride together",
               "hero_headline_1" => "Move together.",
               "not_a_real_key" => "ignored"
             })

    assert updated["tagline"] == "Ride together"
    assert updated["hero_headline_1"] == "Move together."
    refute Map.has_key?(updated, "not_a_real_key")
  end

  test "unknown and non-string payloads are rejected safely" do
    assert {:error, :invalid} = Cms.update_contents(nil)
  end
end
