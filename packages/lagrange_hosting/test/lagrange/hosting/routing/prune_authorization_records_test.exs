defmodule Lagrange.Hosting.Routing.PruneAuthorizationRecordsTest do
  @moduledoc """
  Retention bounds an attacker-driven table (`routing/FR-031`). Each prune runs
  through the worker of `Lagrange.Hosting.Routing.AuthorizationRecord`'s scheduled `:prune`.
  """
  use Lagrange.Platform.DataCase, async: true

  use Oban.Testing, repo: Lagrange.Platform.TestRepo
  import LagrangeTestKit.Config, only: [with_config: 2]

  require Ash.Query

  alias Lagrange.Hosting.Routing.AuthorizationRecord

  defp record(hostname, occurred_at) do
    Ash.create!(
      AuthorizationRecord,
      %{
        hostname: hostname,
        decision: :refused,
        reason: :unregistered,
        occurred_at: occurred_at
      },
      action: :record,
      authorize?: false
    )
  end

  defp days_ago(days), do: DateTime.add(DateTime.utc_now(), -days * 24 * 60 * 60, :second)

  defp exists?(hostname) do
    AuthorizationRecord
    |> Ash.Query.filter(hostname == ^hostname)
    |> Ash.exists?(authorize?: false)
  end

  defp prune do
    worker = AshOban.Info.oban_scheduled_action(AuthorizationRecord, :prune).worker
    assert :ok = perform_job(worker, %{})
  end

  defp with_retention_days(days) do
    previous = Lagrange.Config.get_env(:lagrange_hosting, Lagrange.Hosting.Routing)

    with_config(:lagrange_hosting, [
      {Lagrange.Hosting.Routing, Keyword.put(previous || [], :retention_days, days)}
    ])
  end

  @tag subject: "Lagrange.Hosting.Routing/deletes-records-past-retention-window-keeps-rest"
  test "deletes records past the retention window and keeps the rest" do
    old = "old-#{System.unique_integer([:positive])}.example.com"
    recent = "recent-#{System.unique_integer([:positive])}.example.com"

    record(old, days_ago(45))
    record(recent, days_ago(2))

    prune()

    refute exists?(old)
    assert exists?(recent), "a record inside the window was pruned"
  end

  @tag subject: "Lagrange.Hosting.Routing/boundary-configured-window-hard-coded-routing-fr"
  test "the boundary is the configured window, not a hard-coded one" do
    hostname = "boundary-#{System.unique_integer([:positive])}.example.com"
    record(hostname, days_ago(10))

    prune()
    assert exists?(hostname)

    with_retention_days(5)
    prune()
    refute exists?(hostname)
  end

  @tag subject:
         "Lagrange.Hosting.Routing/prunes-attacker-driven-burst-unregistered-hostname-refusals"
  test "prunes an attacker-driven burst of unregistered-hostname refusals" do
    # `tenant_id` is null on every row, so a delete scoped to a tenant would
    # leave all of them behind.
    hostnames =
      for n <- 1..50 do
        host = "flood-#{n}-#{System.unique_integer([:positive])}.example.com"
        record(host, days_ago(60))
        host
      end

    prune()

    assert Enum.all?(hostnames, &(not exists?(&1))),
           "unregistered-hostname records survived pruning"
  end

  @tag subject: "Lagrange.Hosting.Routing/emits-how-much-pruned-routing-fr-031"
  test "emits how much it pruned" do
    [event] =
      Enum.filter(Lagrange.Hosting.Routing.Telemetry.events(), &(List.last(&1) == :pruned))

    :telemetry.attach(
      "prune-test",
      event,
      fn _event, measurements, _meta, pid -> send(pid, {:pruned, measurements.count}) end,
      self()
    )

    on_exit(fn -> :telemetry.detach("prune-test") end)

    record("emitted-#{System.unique_integer([:positive])}.example.com", days_ago(90))
    prune()

    assert_receive {:pruned, count}
    assert count >= 1
  end
end
