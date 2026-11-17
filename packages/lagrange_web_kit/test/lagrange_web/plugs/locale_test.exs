defmodule LagrangeWeb.Plugs.LocaleTest do
  @moduledoc "A visitor's language choice is kept (`web-shell/FR-438`)."
  use ExUnit.Case, async: true

  import Plug.Conn

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias LagrangeWeb.Plugs.Locale

  defmodule Chinese do
    use Lagrange.Product

    identity do
      name("Chinese")
      currency(:usd)
    end

    locales do
      locale(:zh, name: "中文", english: "Chinese")
    end
  end

  defp request(path, session, accept, user \\ nil) do
    Plug.Test.conn(:get, path)
    |> Plug.Test.init_test_session(session)
    |> put_req_header("accept-language", accept)
    |> assign(:current_user, user)
    |> Locale.call([])
  end

  @tag scenario: "web-shell/FR-438/S1"
  test "a visitor whose browser asks for English opens /?locale=ru and then / in Russian" do
    first = request("/?locale=ru", %{}, "en")
    assert first.assigns.locale == :ru
    assert get_session(first, "locale_choice") == "ru"

    carried = Map.new(["locale_choice", "locale"], &{&1, get_session(first, &1)})
    second = request("/", carried, "en")

    assert second.assigns.locale == :ru
    assert Gettext.get_locale() == "ru"
  end

  @tag scenario: "web-shell/FR-438/S1"
  test "a code the platform does not have is ignored" do
    conn = request("/?locale=xx", %{}, "en")

    assert conn.assigns.locale == :en
    assert get_session(conn, "locale_choice") == nil
  end

  @tag scenario: "web-shell/FR-438/S1"
  test "a signed-in person's stored language still decides their pages" do
    conn = request("/?locale=ru", %{}, "en", %{locale: :en})

    assert conn.assigns.locale == :en
  end

  test "zh-CN resolves to zh only for a product that declares it" do
    assert Locale.parse("zh-CN,zh;q=0.9,en;q=0.5") == :en

    with_config(:lagrange_kernel, product: Chinese)
    assert Locale.parse("zh-CN,zh;q=0.9,en;q=0.5") == :zh
  end
end
