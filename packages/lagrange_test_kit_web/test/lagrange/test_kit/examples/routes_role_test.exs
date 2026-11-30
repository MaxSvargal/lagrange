defmodule Lagrange.TestKit.Examples.RoutesRoleTest do
  @moduledoc "`verification/FR-1590`: a route a lower role may not open is refused, as the access matrix's route rows say."
  # protects: a lower kind that mounts a screen its matrix row refuses fails naming the route and the kind
  use Lagrange.TestKitWeb.Fixture.ConnCase, async: true

  alias Lagrange.Examples.{Matrix, Routes}
  alias Lagrange.TestKitWeb.Fixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @settings ["/settings/users", "/settings/billing", "/settings/open"]

  defmodule Derived do
    use Lagrange.Examples.Routes,
      router: Fixture.Router,
      endpoint: Fixture.Endpoint,
      case: Fixture.ConnCase,
      role: :member,
      roles: [:member, :cashier],
      refused: ["/members/me"],
      requires: [{Fixture.MemberHook, :required}],
      sign_in: "/sign-in",
      sign_in_as: {Fixture.Members, :sign_in_as},
      only: ["/settings/users", "/settings/billing", "/settings/open"],
      register: false
  end

  defp suite(tmp, rows) do
    path = Path.join(tmp, "access.matrix")

    File.write!(
      path,
      Enum.map_join(rows, fn {route, kind, decision} ->
        Enum.join(["route:" <> route, kind, "-", decision], "\t") <> "\n"
      end)
    )

    %{
      sign_in: "/sign-in",
      sign_in_as: {Fixture.Members, :sign_in_as},
      role: :member,
      admitted: [],
      records: [],
      refused: ["/members/me"],
      matrix: path
    }
  end

  defp every(decision), do: for(route <- @settings, do: {route, :cashier, decision})
  defp members, do: for(route <- @settings, do: {route, :member, "allow"})

  defp as(kind, route, suite),
    do: Routes.run({:role, kind}, build_conn(), @endpoint, route, suite)

  defp refused(kind, route, suite),
    do: assert_raise(ExUnit.AssertionError, fn -> as(kind, route, suite) end)

  @tag scenario: "verification/FR-1590/S1"
  test "a lower role that mounts a screen its row refuses fails naming the route and the kind",
       %{tmp_dir: tmp} do
    names = for test <- Derived.__ex_unit__().tests, do: to_string(test.name)

    for route <- @settings,
        kind <- [":member", ":cashier"],
        do: assert("test #{route} as #{kind}" in names)

    suite = suite(tmp, every("refuse") ++ members())
    assert :ok = as(:cashier, "/settings/users", suite)

    error = refused(:cashier, "/settings/open", suite)
    assert error.message =~ "/settings/open as :cashier"
    assert error.message =~ "mounted"

    error = refused(:cashier, "/settings/billing", suite)
    assert error.message =~ "/settings/billing as :cashier"
    assert error.message =~ "/settings/users"
  end

  @tag scenario: "verification/FR-1590/S2"
  test "a refused visit that redirects to a listed path passes, and an allowed kind mounts",
       %{tmp_dir: tmp} do
    suite = suite(tmp, every("refuse") ++ members())
    assert :ok = as(:cashier, "/settings/users", suite)
    assert :ok = as(:member, "/settings/users", suite)

    suite = suite(tmp, every("allow"))
    error = refused(:cashier, "/settings/users", suite)
    assert error.message =~ "/settings/users as :cashier"
    assert error.message =~ "/members/me"
  end

  @tag scenario: "verification/FR-1590/S3"
  test "a route with no row fails naming the route and each kind without one", %{tmp_dir: tmp} do
    suite =
      suite(tmp, [{"/settings/users", :cashier, "refuse"}, {"/settings/users", :member, "allow"}])

    for kind <- [:member, :cashier] do
      error = refused(kind, "/settings/open", suite)
      assert error.message =~ "/settings/open as #{inspect(kind)}"
      assert error.message =~ "no row `route:/settings/open #{kind} -`"
    end
  end

  @tag subject: "verification/FR-1590/rows-written-under-the-loosening-rule"
  test "the writer pins each kind's answer and turns no refusal into allow without a change",
       %{tmp_dir: tmp} do
    suite = suite(tmp, [{"/settings/open", :cashier, "refuse"}])
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_EXAMPLES_WRITE" => "1"})

    assert :ok = as(:cashier, "/settings/users", suite)
    error = refused(:cashier, "/settings/open", suite)
    assert error.message =~ "turns from refuse to allow"

    rows = Map.new(Matrix.read(suite.matrix), &{&1.key, &1.decision})
    assert rows["route:/settings/users\tcashier\t-"] == "refuse"
    assert rows["route:/settings/open\tcashier\t-"] == "refuse"

    LagrangeTestKit.Env.with_env(%{"LAGRANGE_EXAMPLES_CHANGE" => "open-settings"})
    assert :ok = as(:cashier, "/settings/open", suite)

    assert File.read!(suite.matrix) =~
             "route:/settings/open\tcashier\t-\tallow  # change: open-settings"
  end
end
