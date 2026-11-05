defmodule Lagrange.Hosting.StrandedSandboxes do
  @moduledoc """
  Counts the sandboxes recorded `failed` by a host cause and those still
  `starting` past the start's hold, and keeps one operator alert firing
  while either count is above zero (`sandbox/FR-305`). The alert's rule
  names both counts, so a change in them fires a new alert and the
  operators hear of it. A failure the tenant caused, such as
  `:application_failed`, is not counted: no repair pass starts it again,
  so the alert would fire until the tenant fixed its application.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Hosting.ApplicationLiveness
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Workers.ColdStartWorker

  @prefix "sandboxes.stranded: "

  @type counts :: %{failed: non_neg_integer(), stuck: non_neg_integer()}

  @doc "The host-cause failed sandboxes, and those `starting` past the hold at `now`."
  @spec count(DateTime.t()) :: counts()
  def count(now) do
    cutoff = DateTime.add(now, -ApplicationLiveness.hold_ms(), :millisecond)
    host_causes = ColdStartWorker.host_causes()

    %{
      failed:
        count_where(
          Ash.Query.filter(SandboxRecord, state == :failed and failure_reason in ^host_causes)
        ),
      stuck:
        count_where(
          Ash.Query.filter(SandboxRecord, state == :starting and state_changed_at < ^cutoff)
        )
    }
  end

  @doc "Counts at `now:` and fires, replaces or resolves the alert to match."
  @spec evaluate(keyword()) :: counts()
  def evaluate(opts \\ []) do
    now = Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)
    counts = count(now)
    rule = rule(counts)
    firing = Lagrange.Observability.firing_alerts!(@prefix, authorize?: false)

    for alert <- firing, alert.rule != rule do
      Lagrange.Observability.resolve_alert!(alert, %{resolved_at: now}, authorize?: false)
    end

    if rule && not Enum.any?(firing, &(&1.rule == rule)) do
      Lagrange.Observability.fire_alert!(
        %{
          rule: rule,
          resolves: :condition,
          burn: (counts.failed + counts.stuck) * 1.0,
          fired_at: now
        },
        authorize?: false
      )
    end

    counts
  end

  defp rule(%{failed: 0, stuck: 0}), do: nil

  defp rule(%{failed: failed, stuck: stuck}),
    do:
      "#{@prefix}#{failed} failed, #{stuck} starting for over " <>
        "#{div(ApplicationLiveness.hold_ms(), 1_000)} s"

  defp count_where(query), do: Ash.count!(query, authorize?: false)
end
