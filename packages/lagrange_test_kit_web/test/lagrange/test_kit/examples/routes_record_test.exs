defmodule Lagrange.TestKit.Examples.RoutesRecordTest do
  @moduledoc "`verification/FR-060`: a route with a path parameter is visited with a record of each tenant."
  # protects: the note page shows a record of the signed-in tenant and answers not found for another tenant's
  use Lagrange.Examples.Routes,
    router: Lagrange.TestKitWeb.Fixture.Router,
    endpoint: Lagrange.TestKitWeb.Fixture.Endpoint,
    case: Lagrange.TestKitWeb.Fixture.ConnCase,
    role: :member,
    requires: [{Lagrange.TestKitWeb.Fixture.MemberHook, :required}],
    sign_in: "/sign-in",
    sign_in_as: {Lagrange.TestKitWeb.Fixture.Members, :sign_in_as},
    records: [id: {Lagrange.TestKitWeb.Fixture.Notes, :note_id}],
    only: ["/notes/:id"]

  alias Lagrange.TestKitWeb.Fixture.Members
  alias Lagrange.TestKitWeb.Fixture.Notes

  @suite %{
    sign_in: "/sign-in",
    sign_in_as: {Members, :sign_in_as},
    role: :member,
    admitted: [],
    records: [id: {Notes, :note_id}]
  }

  def one_tenant(conn, _role), do: {conn, "acme"}

  def own_first(conn, role) do
    {conn, tenant} = Members.sign_in_as(conn, role)
    Process.put(:own, Process.get(:own, tenant))
    {conn, tenant}
  end

  def leaked(_other), do: Notes.note_id(Process.get(:own))

  @tag scenario: "verification/FR-060/S5"
  @tag subject: "verification/FR-060/S5/a-record-of-each-tenant"
  test "the signed-in visit mounts a record of its tenant and the other tenant's answers not found",
       %{conn: conn} do
    names = for test <- __MODULE__.__ex_unit__().tests, do: to_string(test.name)
    assert Enum.any?(names, &(&1 =~ "/notes/:id signed in"))
    assert Enum.any?(names, &(&1 =~ "/notes/:id with another tenant's record"))
    refute List.keymember?(__lagrange_underivable__(), "/notes/:id", 0)

    for visit <- [:admitted, :not_found],
        do:
          assert(
            Lagrange.Examples.Routes.run(visit, conn, @endpoint, "/notes/:id", @suite) == :ok
          )
  end

  @tag scenario: "verification/FR-060/S2"
  @tag subject: "verification/FR-060/S2/another-tenants-record"
  test "a page that renders another tenant's record fails naming the route", %{conn: conn} do
    assert Lagrange.Examples.Routes.run(:not_found, conn, @endpoint, "/notes/:id", @suite) == :ok

    suite = %{@suite | sign_in_as: {__MODULE__, :own_first}, records: [id: {__MODULE__, :leaked}]}

    error =
      assert_raise ExUnit.AssertionError, fn ->
        Lagrange.Examples.Routes.run(:not_found, conn, @endpoint, "/notes/:id", suite)
      end

    assert error.message =~ "/notes/:id with another tenant's record"
    assert error.message =~ "200"
  end

  @tag subject: "verification/FR-060/one-tenant-proves-nothing"
  test "a sign-in that answers one tenant twice fails the other-tenant example", %{conn: conn} do
    suite = %{@suite | sign_in_as: {__MODULE__, :one_tenant}}

    error =
      assert_raise ExUnit.AssertionError, fn ->
        Lagrange.Examples.Routes.run(:not_found, conn, @endpoint, "/notes/:id", suite)
      end

    assert error.message =~ "one tenant twice"
  end

  @tag subject: "verification/FR-060/records-need-a-sign-in"
  test "records: without sign_in_as: does not compile" do
    error =
      assert_raise CompileError, fn ->
        Code.eval_string("""
        use Lagrange.Examples.Routes,
          router: Lagrange.TestKitWeb.Fixture.Router,
          endpoint: Lagrange.TestKitWeb.Fixture.Endpoint,
          case: Lagrange.TestKitWeb.Fixture.ConnCase,
          role: :member,
          requires: [{Lagrange.TestKitWeb.Fixture.MemberHook, :required}],
          sign_in: "/sign-in",
          records: [id: {Lagrange.TestKitWeb.Fixture.Notes, :note_id}]
        """)
      end

    assert Exception.message(error) =~ "records: needs sign_in_as:"
  end
end
