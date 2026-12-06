defmodule VirtualStageWeb.TravelerAlertsTest do
  use VirtualStageWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias VirtualStage.{Fixtures, Repo, Transit}
  alias VirtualStage.Transit.RouteAlert

  setup do
    Fixtures.settings!()
    traveler = Fixtures.user!(%{full_name: "Alert Rider", vibe_tags: ["Quiet Ride"]})
    %{traveler: traveler}
  end

  defp sign_in(conn, user),
    do: Plug.Test.init_test_session(conn, %{"user_id" => user.id, "role" => "traveler"})

  defp create_alert!(traveler, origin \\ "Juja Stage", destination \\ "Afya Centre CBD") do
    {:ok, alert} =
      Transit.create_route_alert(traveler, %{
        origin_name: origin,
        origin_point: Fixtures.stage_point(origin),
        destination_name: destination,
        destination_point: Fixtures.stage_point(destination),
        desired_time: DateTime.add(DateTime.utc_now(), 86_400, :second)
      })

    alert
  end

  test "lists and edits a route alert", %{conn: conn, traveler: traveler} do
    alert = create_alert!(traveler)
    {:ok, view, html} = live(sign_in(conn, traveler), "/alerts")

    assert html =~ "Route alerts"
    assert has_element?(view, "#route-alert-#{alert.id}")
    assert html =~ "Juja Stage"

    render_click(view, "edit", %{"id" => alert.id})
    assert has_element?(view, "#route-alert-edit-form")

    render_submit(view, "update_alert", %{
      "alert" => %{
        "origin_name" => "Ruiru Stage",
        "destination_name" => "Afya Centre CBD",
        "desired_time" =>
          DateTime.add(DateTime.utc_now(), 172_800, :second)
          |> Calendar.strftime("%Y-%m-%dT%H:%M")
      }
    })

    updated = Repo.get!(RouteAlert, alert.id)
    assert updated.origin_name == "Ruiru Stage"
    assert render(view) =~ "Route alert updated"
  end

  test "pauses, resumes, cancels and deletes alerts", %{conn: conn, traveler: traveler} do
    first = create_alert!(traveler)
    second = create_alert!(traveler, "Ruiru Stage", "Afya Centre CBD")
    {:ok, view, _html} = live(sign_in(conn, traveler), "/alerts")

    render_click(view, "status", %{"id" => first.id, "status" => "paused"})
    assert Repo.get!(RouteAlert, first.id).status == :paused

    render_click(view, "status", %{"id" => first.id, "status" => "active"})
    assert Repo.get!(RouteAlert, first.id).status == :active

    render_click(view, "status", %{"id" => first.id, "status" => "cancelled"})
    assert Repo.get!(RouteAlert, first.id).status == :cancelled

    render_click(view, "delete", %{"id" => second.id})
    refute Repo.get(RouteAlert, second.id)
  end
end
