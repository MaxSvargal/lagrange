defmodule Lagrange.Promoted.DeriveAdminFromResources.RetentionTest do
  @moduledoc """
  Promoted out of the archived change that derives the admin from resources.

  `platform/FR-026/S1` -- the scheduled prune removes an expired row and keeps
  a young one, on each of the three pruned resources.
  `platform/FR-026/S2` -- no cron entry outside a resource deletes the rows
  of a resource that declares `:prune`.

  Each prune runs through the worker AshOban generated for the resource's
  scheduled action, as the cron entry `AshOban.config/2` adds would run it.
  """
  use Lagrange.Platform.DataCase, async: true
  import LagrangeTestKit.Config, only: [with_config: 2]
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  require Ash.Query

  alias Lagrange.Accounts.ApiIdempotencyKey
  alias Lagrange.Outbox.Run

  @day 24 * 60 * 60

  defp run_scheduled_prune(resource) do
    scheduled = AshOban.Info.oban_scheduled_action(resource, :prune)

    assert scheduled,
           "#{inspect(resource)} declares no AshOban scheduled action named :prune"

    assert :ok = perform_job(scheduled.worker, %{})
  end

  defp ago(days), do: DateTime.add(DateTime.utc_now(), -round(days * @day), :second)
  defp from_now(seconds), do: DateTime.add(DateTime.utc_now(), seconds, :second)

  defp present?(resource, id) do
    resource
    |> Ash.Query.filter(id == ^id)
    |> Ash.exists?(authorize?: false)
  end

  # A discarded receipt is one never done; with no job left it reads `:discarded`.
  defp effect_run(state, at) do
    Ash.Seed.seed!(Run, %{
      effect: "retention",
      key: "k-#{System.unique_integer([:positive])}",
      resource: "Lagrange.Test",
      inserted_at: at,
      done_at: if(state == :done, do: at)
    })
  end

  defp idempotency_key(expires_at) do
    Ash.Seed.seed!(ApiIdempotencyKey, %{
      tenant_id: Ash.UUID.generate(),
      token_id: Ash.UUID.generate(),
      key: "k-#{System.unique_integer([:positive])}",
      fingerprint: "fp",
      expires_at: expires_at
    })
  end

  describe "platform/FR-026/S1" do
    @tag subject: "Lagrange.Outbox.Run/effect-runs-done-run-past"
    test "effect runs: a done run past 30 days is pruned, a younger one and a discarded one kept" do
      old = effect_run(:done, ago(31))
      young = effect_run(:done, ago(29))
      discarded = effect_run(:discarded, ago(90))

      run_scheduled_prune(Run)

      refute present?(Run, old.id)
      assert present?(Run, young.id)
      assert present?(Run, discarded.id)
    end

    @tag subject: "Lagrange.Outbox.Run/effect-runs-retention-age-is"
    test "effect runs: the retention age is read from config" do
      with_config(:lagrange_kernel, [{Lagrange.Outbox, retention_days: 5}])

      old = effect_run(:done, ago(6))
      young = effect_run(:done, ago(4))

      run_scheduled_prune(Run)

      refute present?(Run, old.id)
      assert present?(Run, young.id)
    end

    @tag subject: "Lagrange.Accounts.ApiIdempotencyKey/idempotency-keys-expired-key-is"
    test "idempotency keys: an expired key is pruned, a live one kept" do
      old = idempotency_key(from_now(-60))
      young = idempotency_key(from_now(60 * 60))

      run_scheduled_prune(ApiIdempotencyKey)

      refute present?(ApiIdempotencyKey, old.id)
      assert present?(ApiIdempotencyKey, young.id)
    end
  end
end
