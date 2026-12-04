defmodule VirtualStage.CmsTest do
  use VirtualStage.DataCase, async: true

  alias VirtualStage.Cms

  test "the migration seeds the editable Vroom landing copy" do
    content = Cms.content_map()

    assert content["tagline"] == "Commuter together"
    assert content["app_name"] == "Vroom"
    assert content["colour_scheme"] == "blue"
    assert content["hero_headline_1"] == "Share the road."
    assert content["hero_headline_2"] == "Split the fare."
    assert content["support_email"] == "hi@vroom.com"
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

  test "brand settings expose the app name, tagline and colour scheme" do
    brand = Cms.brand()

    assert brand.app_name == "Vroom"
    assert brand.tagline == "Commuter together"
    assert brand.colour_scheme == "blue"
    assert brand.theme_style =~ "#0284C7"

    assert {:ok, _} =
             Cms.update_contents(%{
               "app_name" => "Komiuta",
               "tagline" => "Move together",
               "colour_scheme" => "emerald"
             })

    brand = Cms.brand()
    assert brand.app_name == "Komiuta"
    assert brand.tagline == "Move together"
    assert brand.colour_scheme == "emerald"
    assert brand.theme_style =~ "#059669"
  end

  test "unknown colour schemes fall back to the Vroom blue theme" do
    assert {:ok, _} = Cms.update_contents(%{"colour_scheme" => "not-a-theme"})
    assert Cms.brand().colour_scheme == "blue"
  end

  test "an intentionally empty CMS announcement can be saved" do
    assert {:ok, _} = Cms.update_contents(%{"announcement" => ""})
    assert Cms.content_map()["announcement"] == ""
  end
end
