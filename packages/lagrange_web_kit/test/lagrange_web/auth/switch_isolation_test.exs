defmodule LagrangeWeb.Auth.SwitchIsolationTest do
  @moduledoc "Switching organizations leaves nothing of the old one reachable (`accounts/FR-052`)."
  use Lagrange.Platform.DataCase, async: true

  @moduletag :capture_log

  import Phoenix.ConnTest

  alias Lagrange.Accounts.Binding
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Platform.TestSupport.Notes
  alias Lagrange.Scope

  @endpoint LagrangeWebKit.TestEndpoint

  setup do
    a = Generators.Tenancy.active_tenant()
    b = Generators.Tenancy.active_tenant()
    {user, _password} = Generators.Accounts.confirmed_user()
    Generators.Accounts.membership(user, a)
    Generators.Accounts.membership(user, b)

    {:ok, in_a} = Binding.bind(user, a.id)
    {:ok, in_b} = Binding.bind(user, b.id)

    %{
      a: a,
      b: b,
      user: user,
      a_project: Notes.create_note!("a's project", scope: in_a),
      b_project: Notes.create_note!("b's project", scope: in_b)
    }
  end

  defp through_router(method, path, user, session) do
    build_conn(method, path)
    |> Plug.Test.init_test_session(session)
    |> AshAuthentication.Plug.Helpers.store_in_session(user)
    |> Plug.Conn.put_private(:plug_skip_csrf_protection, true)
    |> Plug.Conn.put_private(:phoenix_endpoint, @endpoint)
    |> Map.put(:secret_key_base, @endpoint.config(:secret_key_base))
    |> LagrangeWeb.Test.PickerRouter.call(LagrangeWeb.Test.PickerRouter.init([]))
  end

  defp ids(scope), do: for(note <- Notes.list_notes!(scope: scope), do: note.id)

  @tag scenario: "accounts/FR-052/S1"
  test "the old organization's project is not reachable by its identifier", ctx do
    switched =
      through_router(:post, "/organizations/#{ctx.b.id}", ctx.user, %{"tenant_id" => ctx.a.id})

    assert Plug.Conn.get_session(switched, "tenant_id") == ctx.b.id

    {:ok, scope} = Binding.from_session(Plug.Conn.get_session(switched), ctx.user)
    assert Scope.tenant_id(scope) == ctx.b.id

    assert {:error, _not_found} = Notes.get_note(ctx.a_project.id, scope: scope)
    assert {:ok, %{id: b_id}} = Notes.get_note(ctx.b_project.id, scope: scope)
    assert b_id == ctx.b_project.id
    assert ids(scope) == [ctx.b_project.id]
  end

  @tag scenario: "accounts/FR-052/S2"
  test "two sessions of one user do not cross", ctx do
    {:ok, session_a} = Binding.from_session(%{"tenant_id" => ctx.a.id}, ctx.user)
    {:ok, session_b} = Binding.from_session(%{"tenant_id" => ctx.b.id}, ctx.user)

    assert ids(session_a) == [ctx.a_project.id]
    assert ids(session_b) == [ctx.b_project.id]

    assert {:error, _not_found} = Notes.get_note(ctx.b_project.id, scope: session_a)
    assert {:error, _not_found} = Notes.get_note(ctx.a_project.id, scope: session_b)
  end
end
