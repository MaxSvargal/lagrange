defmodule LagrangeWeb.SessionBindingTest do
  @moduledoc "A product's pages bind a session through `LagrangeWeb.SessionBinding` (`web-shell/FR-446`)."
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Accounts.OrganizationCreation
  alias Lagrange.Platform.TestSupport.Generators
  alias LagrangeWeb.SessionBinding

  @established [:lagrange, :accounts, :binding, :established]

  setup do
    tenant = Generators.Tenancy.active_tenant()
    {member, _} = Generators.Accounts.confirmed_user()
    {stranger, _} = Generators.Accounts.confirmed_user()
    Generators.Accounts.membership(member, tenant)

    parent = self()
    id = "session-binding-#{inspect(make_ref())}"

    :telemetry.attach(id, @established, fn _, _, metadata, _ -> send(parent, metadata) end, nil)
    on_exit(fn -> :telemetry.detach(id) end)

    %{tenant: tenant, member: member, stranger: stranger}
  end

  defp session(values), do: Plug.Test.init_test_session(Plug.Test.conn(:post, "/"), values)

  @tag scenario: "web-shell/FR-446/S1"
  test "a member enters, the binding is announced, and the stored path is taken", ctx do
    conn = session(%{return_to: "/invitations/x"})

    assert {:ok, conn, "/invitations/x"} = SessionBinding.enter(conn, ctx.member, ctx.tenant.id)
    assert Plug.Conn.get_session(conn, "tenant_id") == ctx.tenant.id
    assert Plug.Conn.get_session(conn, :return_to) == nil

    user_id = ctx.member.id
    tenant_id = ctx.tenant.id
    assert_receive %{user_id: ^user_id, tenant_id: ^tenant_id}
  end

  @tag scenario: "web-shell/FR-446/S2"
  test "a stranger is refused and the session names no organization", ctx do
    conn = session(%{})

    assert {:error, reason} = SessionBinding.enter(conn, ctx.stranger, ctx.tenant.id)
    assert SessionBinding.refusal_status(reason) == 403
    assert Plug.Conn.get_session(conn, "tenant_id") == nil
    refute_received %{user_id: _}
  end

  @tag scenario: "web-shell/FR-446/S3"
  test "a refused name comes back cut to the bound" do
    bound = OrganizationCreation.name_max_length()
    form = SessionBinding.creation_form(String.duplicate("a", bound + 50))

    assert String.length(form[:name].value) == bound
    assert SessionBinding.creation_form(<<0xFF>>)[:name].value == ""
    assert SessionBinding.creation_status(:name_taken) == 409
  end
end
