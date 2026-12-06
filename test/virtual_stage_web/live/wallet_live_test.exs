defmodule VirtualStageWeb.WalletLiveTest do
  use VirtualStageWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  import Ecto.Query

  alias VirtualStage.{Billing, Fixtures, Repo}
  alias VirtualStage.Billing.MpesaCheckoutRequest

  setup do
    Fixtures.settings!()
    user = Fixtures.user!(%{wallet_balance_kes: Decimal.new("100.00"), free_traveler_credits: 2})
    %{user: user}
  end

  defp sign_in(conn, user) do
    conn |> Plug.Test.init_test_session(%{"user_id" => user.id, "role" => "traveler"})
  end

  test "wallet shows balance, credits and fee configuration", %{conn: conn, user: user} do
    {:ok, view, html} = live(sign_in(conn, user), "/wallet")

    assert html =~ "Your stage balance"
    assert html =~ "100.00"
    assert html =~ "Free traveler swipes"
    assert has_element?(view, "#topup-form")
  end

  test "M-Pesa top up credits the wallet exactly once", %{conn: conn, user: user} do
    {:ok, view, _html} = live(sign_in(conn, user), "/wallet")

    html =
      view
      |> form("#topup-form", %{amount: "500"})
      |> render_submit()

    assert html =~ "Enter your M-Pesa PIN"

    checkout =
      Repo.one!(
        from c in MpesaCheckoutRequest,
          where: c.user_id == ^user.id,
          order_by: [desc: c.inserted_at],
          limit: 1
      )

    assert {:ok, _} = Billing.confirm_checkout(checkout.checkout_request_id, "TEST123")

    html = render(view)
    assert html =~ "600.00"

    assert Decimal.equal?(
             Repo.get!(VirtualStage.Accounts.User, user.id).wallet_balance_kes,
             Decimal.new("600.00")
           )

    assert [_] = Billing.list_transactions(user)
  end

  test "saves, uses and resets an M-Pesa payer number", %{conn: conn, user: user} do
    {:ok, view, _html} = live(sign_in(conn, user), "/wallet")

    view
    |> form("#payer-form", %{payer_phone: "+254 711 000 999"})
    |> render_submit()

    saved = Repo.get!(VirtualStage.Accounts.User, user.id)
    assert saved.saved_mpesa_phone == "+254711000999"
    assert has_element?(view, "#payer-form input[name='payer_phone'][value='+254711000999']")

    html =
      view
      |> form("#topup-form", %{amount: "500"})
      |> render_submit()

    assert html =~ "STK push sent to +254711000999"

    render_click(view, "clear_payer")
    assert Repo.get!(VirtualStage.Accounts.User, user.id).saved_mpesa_phone == nil

    assert has_element?(
             view,
             "#payer-form input[name='payer_phone'][value='#{user.phone_number}']"
           )
  end

  test "wallet renders the eco-impact milestone widget", %{conn: conn} do
    user =
      Fixtures.user!(%{
        full_name: "Wanjiku Kamau",
        total_co2_saved_kg: Decimal.new("45.00"),
        total_shared_rides: 7
      })

    {:ok, view, html} = live(sign_in(conn, user), "/wallet")

    assert has_element?(view, "#eco-impact-widget")
    assert html =~ "Eco-impact"
    assert html =~ "Karura trees"
    assert html =~ "Fuel saved"
    assert html =~ "45.0"
    assert html =~ "19.5"
    assert html =~ "2"
    assert html =~ "Next Karura tree"
  end
end
