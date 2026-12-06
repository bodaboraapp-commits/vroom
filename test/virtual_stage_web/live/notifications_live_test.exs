defmodule VirtualStageWeb.NotificationsLiveTest do
  use VirtualStageWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias VirtualStage.{Fixtures, Notifications}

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
