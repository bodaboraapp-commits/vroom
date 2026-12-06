defmodule VirtualStageWeb.NotificationsLiveTest do
  use VirtualStageWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias VirtualStage.{Fixtures, Notifications}

  test "toggles push, SMS and route-alert delivery preferences", %{conn: conn} do
    user = Fixtures.user!(%{full_name: "Preference Rider"})
    conn = Plug.Test.init_test_session(conn, %{"user_id" => user.id, "role" => "traveler"})

    {:ok, view, _html} = live(conn, "/notifications")

    assert has_element?(view, "#pref-push[aria-pressed='true']")

    render_click(view, "toggle_preference", %{"key" => "push"})

    assert VirtualStage.Accounts.notification_preferences(
             VirtualStage.Repo.get!(VirtualStage.Accounts.User, user.id)
           )["push"] == false

    assert has_element?(view, "#pref-push[aria-pressed='false']")

    render_click(view, "toggle_preference", %{"key" => "sms"})
    render_click(view, "toggle_preference", %{"key" => "route_alerts"})

    saved = VirtualStage.Repo.get!(VirtualStage.Accounts.User, user.id)
    prefs = VirtualStage.Accounts.notification_preferences(saved)
    assert prefs["push"] == false
    assert prefs["sms"] == false
    assert prefs["route_alerts"] == false
    assert has_element?(view, "a[href='/alerts']")
  end

  test "the inbox lists notifications and marks them read", %{conn: conn} do
    user = Fixtures.user!(%{full_name: "Inbox Rider"})

    {:ok, notification} =
      Notifications.create(user.id, %{
        kind: "match",
        title: "New match request",
        body: "A rider is waiting at your stage.",
        url: "/driver"
      })

    conn = Plug.Test.init_test_session(conn, %{"user_id" => user.id, "role" => "traveler"})

    {:ok, view, html} = live(conn, "/notifications")

    assert html =~ "New match request"
    assert has_element?(view, "#notification-#{notification.id}")
    assert Notifications.unread_count(user.id) == 1

    view |> element("#notification-#{notification.id} button", "Mark read") |> render_click()

    assert Notifications.unread_count(user.id) == 0
  end
end
