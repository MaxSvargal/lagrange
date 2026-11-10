defmodule LagrangeWeb.Live.PasskeyOfferTest do
  @moduledoc "A confirmed person is offered a passkey by the browser alone (`web-shell/FR-437`)."
  use Lagrange.Platform.DataCase, async: true

  import Phoenix.LiveViewTest

  alias Lagrange.Platform.TestSupport.Generators
  alias LagrangeWeb.Live.PasskeyOffer
  alias LagrangeWeb.Plugs.TakePasskeyOffer

  defp first_page(mode) do
    Plug.Test.conn(:get, "/")
    |> Plug.Test.init_test_session(%{"offer_passkey" => mode})
    |> TakePasskeyOffer.call([])
  end

  defp mounted(session) do
    {user, _password} = Generators.Accounts.confirmed_user()

    socket = %Phoenix.LiveView.Socket{
      assigns: %{__changed__: %{}, current_user: user},
      private: %{live_temp: %{}, lifecycle: %Phoenix.LiveView.Lifecycle{}}
    }

    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{
      :identity_base_url => "https://studio.example.test"
    })

    {:cont, socket} = PasskeyOffer.on_mount(:default, %{}, session, socket)
    socket.assigns.passkey_offer
  end

  defp page(offer) do
    render_component(&PasskeyOffer.notice/1, offer: offer)
    |> LazyHTML.from_fragment()
  end

  @tag scenario: "web-shell/FR-437/S1"
  test "the first page after a confirmation carries the hook in native mode and no visible notice" do
    conn = first_page("native")
    assert PasskeyOffer.session(conn) == %{"offer_passkey" => "native"}
    assert Plug.Conn.get_session(conn, "offer_passkey") == nil

    offer = mounted(PasskeyOffer.session(conn))
    doc = page(offer)

    assert [hook] = doc |> LazyHTML.query("#passkey-offer[data-mode=native]") |> Enum.to_list()
    assert LazyHTML.attribute(hook, "hidden") != []
    refute LazyHTML.text(doc) =~ "Add a passkey"

    assert doc |> LazyHTML.query("#passkey-offer-add, #passkey-offer-decline") |> Enum.to_list() ==
             []
  end

  @tag scenario: "web-shell/FR-437/S1"
  test "a password sign-in still shows the notice" do
    offer = mounted(PasskeyOffer.session(first_page(true)))
    doc = page(offer)

    assert LazyHTML.text(doc) =~ "Add a passkey?"
    assert [_] = doc |> LazyHTML.query("#passkey-offer-add") |> Enum.to_list()
    assert doc |> LazyHTML.query("#passkey-offer[data-mode]") |> Enum.to_list() == []
  end
end
