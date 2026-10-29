defmodule Lagrange.Promoted.RunTheSerialTestsAsync.CommittingTenantTest.Sandboxed do
  @moduledoc """
  Promoted out of the archived change run-the-serial-tests-async.

  `testing/FR-083/S1`: the async sandboxed test that runs beside the committing one.
  """
  use Lagrange.Platform.DataCase, async: true

  @tag scenario: "testing/FR-083/S1"
  test "an async sandboxed test reads its own tenant's rows beside a committing test" do
    tenant = Ecto.UUID.generate()

    for i <- 1..20 do
      Repo.query!(
        "INSERT INTO tenant_notes (id, tenant_id, body, inserted_at) VALUES ($1, $2, $3, now())",
        [
          Ecto.UUID.dump!(Ecto.UUID.generate()),
          Ecto.UUID.dump!(tenant),
          "sandboxed #{i}"
        ]
      )
    end

    assert %{rows: [[20]]} =
             Repo.query!("SELECT count(*) FROM tenant_notes WHERE tenant_id = $1", [
               Ecto.UUID.dump!(tenant)
             ])
  end
end

defmodule Lagrange.Promoted.RunTheSerialTestsAsync.CommittingTenantTest do
  @moduledoc """
  Promoted out of the archived change run-the-serial-tests-async.

  `testing/FR-083/S1`: a test that commits deletes only its own tenants' rows
  when it ends, and runs beside async sandboxed tests.
  """
  use Lagrange.Platform.DataCase, async: true
  use ExUnitProperties

  alias LagrangeTestKit.Database

  @moduletag :committing

  defp insert!(tenant, body) do
    Repo.query!(
      "INSERT INTO tenant_notes (id, tenant_id, body, inserted_at) VALUES ($1, $2, $3, now())",
      [
        Ecto.UUID.dump!(Ecto.UUID.generate()),
        Ecto.UUID.dump!(tenant),
        body
      ]
    )
  end

  defp count(tenant) do
    %{rows: [[n]]} =
      Repo.query!("SELECT count(*) FROM tenant_notes WHERE tenant_id = $1", [
        Ecto.UUID.dump!(tenant)
      ])

    n
  end

  @tag subject: "testing/FR-083/concurrent-writers-keep-their-rows"
  test "two writers race on the test's own tenant and both commit" do
    tenant = Database.committing_tenant(Repo)
    parent = self()

    writers =
      for w <- 1..2 do
        spawn(fn ->
          :ok = Ecto.Adapters.SQL.Sandbox.checkout(Repo, sandbox: false)
          for i <- 1..20, do: insert!(tenant, "writer #{w} note #{i}")
          send(parent, {:written, self()})
        end)
      end

    for pid <- writers, do: assert_receive({:written, ^pid}, 15_000)
    assert count(tenant) == 40
  end

  @tag subject: "testing/FR-083/delete-removes-only-own-tenants"
  property "deleting a tenant removes its rows and keeps every other tenant's" do
    check all(
            own <- integer(0..8),
            others <- list_of(integer(0..5), min_length: 1, max_length: 4),
            max_runs: 25
          ) do
      tenant = Ecto.UUID.generate()
      other_tenants = Enum.map(others, &{Ecto.UUID.generate(), &1})

      for i <- 1..own//1, do: insert!(tenant, "own #{i}")
      for {other, n} <- other_tenants, i <- 1..n//1, do: insert!(other, "other #{i}")

      Database.delete_tenant!(Repo, tenant)

      assert count(tenant) == 0
      for {other, n} <- other_tenants, do: assert(count(other) == n)
      for {other, _} <- other_tenants, do: Database.delete_tenant!(Repo, other)
    end
  end
end
