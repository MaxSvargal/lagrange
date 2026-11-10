defmodule LagrangeWeb.Auth.IdentityWordsTest do
  @moduledoc """
  The identity surfaces read in the session's language (`web-shell/FR-435`),
  and a password field takes the product's control (`web-shell/FR-436`).
  """
  use Lagrange.Platform.DataCase, async: true

  @moduletag :capture_log

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.ConnTest
  import Phoenix.LiveViewTest

  alias Lagrange.Accounts.User
  alias Lagrange.Platform.TestSupport.Generators
  alias LagrangeWeb.Auth.IdentityForm
  alias LagrangeWeb.Auth.ResetForm

  @endpoint LagrangeWebKit.TestEndpoint

  setup do
    previous = Gettext.get_locale()
    on_exit(fn -> Gettext.put_locale(previous) end)
  end

  defp strategy, do: AshAuthentication.Info.strategy!(User, :password)

  defp overrides(front_door?) do
    front = if front_door?, do: [LagrangeWeb.FrontDoorAuthOverrides], else: []
    front ++ [LagrangeWeb.AuthOverrides, AshAuthentication.Phoenix.Overrides.Default]
  end

  defp identity(action, extra \\ %{}) do
    render_component(
      IdentityForm,
      Map.merge(
        %{
          id: "identity-#{action}",
          action: action,
          strategy: strategy(),
          overrides: overrides(action == :register)
        },
        extra
      )
    )
  end

  defp submit_text(html) do
    html
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("button[type=submit]")
    |> LazyHTML.text()
    |> String.trim()
  end

  @tag scenario: "web-shell/FR-435/S1"
  test "the sign-in, registration and reset buttons read in Russian" do
    Gettext.put_locale("ru")

    assert identity(:sign_in) |> submit_text() == ru("Sign in")
    assert identity(:register) |> submit_text() == ru("Create account")

    reset =
      render_component(ResetForm, %{
        id: "reset",
        overrides: overrides(false),
        client: nil
      })

    assert submit_text(reset) == ru("Send reset instructions")

    Gettext.put_locale("en")
    assert identity(:sign_in) |> submit_text() == "Sign in"
    assert identity(:register) |> submit_text() == "Create account"
  end

  @tag scenario: "web-shell/FR-435/S2"
  test "the organization picker reads in Russian" do
    {user, _password} = Generators.Accounts.confirmed_user()
    user = Ash.Seed.update!(user, %{locale: :ru})
    Generators.Accounts.membership(user, Generators.Tenancy.active_tenant())
    Generators.Accounts.membership(user, Generators.Tenancy.active_tenant())

    conn =
      build_conn(:get, "/organizations")
      |> Plug.Test.init_test_session(%{})
      |> AshAuthentication.Plug.Helpers.store_in_session(user)
      |> Plug.Conn.put_private(:phoenix_endpoint, @endpoint)
      |> Map.put(:secret_key_base, @endpoint.config(:secret_key_base))
      |> LagrangeWeb.Test.Router.call(LagrangeWeb.Test.Router.init([]))

    assert conn.status == 200
    body = conn.resp_body
    assert body =~ ru("Choose an organization")

    form =
      body
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("#create-organization")
      |> LazyHTML.text()

    assert form =~ ru("Name")
    assert form =~ ru("Create organization")
    refute body =~ "Choose an organization"
    refute form =~ "Create organization"
  end

  defp adornment(assigns) do
    [
      %{
        __slot__: :password_adornment,
        inner_block: fn _changed, input_id ->
          assigns = %{input_id: input_id}
          ~H"<i data-adorns={@input_id}></i>"
        end
      }
    ]
    |> then(&Map.put(assigns, :password_adornment, &1))
  end

  defp adorned_ids(html) do
    html
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("[data-adorns]")
    |> LazyHTML.attribute("data-adorns")
  end

  defp input_ids(html, type) do
    html
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("input[type=#{type}]")
    |> LazyHTML.attribute("id")
  end

  @tag scenario: "web-shell/FR-436/S1"
  test "the password adornment renders once per password input, given its id, never for the email" do
    for action <- [:sign_in, :register] do
      html = identity(action, adornment(%{}))
      passwords = input_ids(html, "password")

      assert length(passwords) == if(action == :register, do: 2, else: 1)
      assert adorned_ids(html) == passwords
      refute Enum.any?(input_ids(html, "email"), &(&1 in adorned_ids(html)))
    end

    assert identity(:sign_in) |> adorned_ids() == []
  end

  defp ru(msgid) do
    translated =
      Gettext.with_locale(LagrangeWeb.Gettext, "ru", fn ->
        Gettext.dgettext(LagrangeWeb.Gettext, "default", msgid)
      end)

    refute translated == msgid
    translated
  end
end
