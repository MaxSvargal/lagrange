defmodule Lagrange.Observability do
  @moduledoc """
  Telemetry derived from declarations (`observability/FR-001`..`FR-008`):
  the span door, the metric list, the alert rules and the funnel rows.
  """
  @moduledoc tier: :public

  use Lagrange.Domain,
    ash: [otp_app: :lagrange_observability],
    boundary: [check: [in: false, out: false]]

  require Ash.Query

  alias Lagrange.Observability.Alert
  alias Lagrange.Observability.FunnelEvent
  alias Lagrange.Observability.Rollup
  alias Lagrange.Observability.Source

  resources do
    resource FunnelEvent do
      define(:record_funnel_step, action: :record)
    end

    resource Rollup do
      define(:record_rollup, action: :record)
    end

    resource Alert do
      define(:fire_alert, action: :fire)
      define(:firing_alerts, action: :firing, args: [:prefix])
      define(:firing_notices, action: :notices)
      define(:observe_alert, action: :observe)
      define(:resolve_alert, action: :resolve)
    end

    resource Source do
      define(:enroll_source, action: :enroll, args: [:name, :kind, :owner])
      define(:revoke_source, action: :revoke)
      define(:list_sources, action: :read)
    end

    resource Lagrange.Observability.Batch
    resource Lagrange.Observability.Event
    resource Lagrange.Observability.HourRollup

    resource Lagrange.Observability.State do
      define(:list_states, action: :read)
      define(:put_state, action: :put, args: [:subject_kind, :subject_key, :value])
    end

    resource Lagrange.Observability.StateEvent do
      define(:state_history, action: :history, args: [:subject_kind, :subject_key])
      define(:state_changes, action: :since, args: [:kinds, :from])
    end
  end

  @doc "The resolution `series/4` reads `seconds` at, sampled every `interval` seconds."
  defdelegate resolution(seconds, interval), to: Lagrange.Observability.Series

  @doc """
  Calls `function` with `args` on the engine's observed side, the module
  `config :lagrange_observability, Lagrange.Observability, engine:` names; `default` when none
  is configured.
  """
  @spec engine(atom(), list(), term()) :: term()
  def engine(function, args, default) do
    case Lagrange.Config.get_env(:lagrange_observability, __MODULE__, [])[:engine] do
      nil -> default
      module -> apply(module, function, args)
    end
  end

  @doc "Runs `fun` inside a span under `prefix`."
  @spec span([atom()], map() | keyword(), (-> result)) :: result when result: term()
  defdelegate span(prefix, metadata, fun), to: Lagrange.Resource.Span

  @doc "Every derived metric, built once per node."
  @spec metrics() :: [Telemetry.Metrics.t()]
  def metrics do
    case :persistent_term.get({__MODULE__, :metrics}, nil) do
      nil ->
        built = Lagrange.Observability.Metrics.all()
        :persistent_term.put({__MODULE__, :metrics}, built)
        built

      built ->
        built
    end
  end

  @doc "Every alert rule derived from a declared objective, and the health rules."
  @spec alert_rules() :: [Lagrange.Observability.AlertRule.t()]
  defdelegate alert_rules, to: Lagrange.Observability.AlertRule, as: :all

  @doc "How many times `funnel`'s `step` was reached, for one tenant or all."
  @spec funnel_count(atom(), atom(), keyword()) :: non_neg_integer()
  def funnel_count(funnel, step, opts \\ []) do
    query = Ash.Query.filter(FunnelEvent, funnel == ^funnel and step == ^step)

    query =
      case Keyword.get(opts, :tenant_id) do
        nil -> query
        tenant_id -> Ash.Query.filter(query, tenant_id == ^tenant_id)
      end

    Ash.count!(query, authorize?: false)
  end

  @doc "`:ok` when every metric name reads back to a declaration, else each failing name."
  @spec check_names([String.t()]) :: :ok | {:error, [{String.t(), String.t()}]}
  defdelegate check_names(names), to: Lagrange.Observability.Names, as: :check

  @doc "Judges every alert rule now, firing and resolving alerts."
  @spec evaluate_objectives(keyword()) :: [Lagrange.Observability.Objectives.judged()]
  def evaluate_objectives(opts \\ []),
    do:
      Lagrange.Observability.Objectives.evaluate(
        Keyword.get_lazy(opts, :rules, &alert_rules/0),
        opts
      )

  @doc "Deletes rollups older than `older_than_days:`."
  @spec prune_rollups(keyword()) :: :ok
  def prune_rollups(opts) do
    cutoff = DateTime.add(DateTime.utc_now(), -Keyword.fetch!(opts, :older_than_days), :day)

    Ash.bulk_destroy!(Rollup, :prune, %{cutoff: cutoff},
      authorize?: false,
      strategy: [:atomic],
      return_errors?: true
    )

    :ok
  end

  @doc """
  `metric` of `source` over `range`, `{from, to}` or the seconds before
  `now:`, at the finest resolution with at most 2,000 points.
  """
  @spec series(String.t(), Source.t(), {DateTime.t(), DateTime.t()} | pos_integer(), keyword()) ::
          Lagrange.Observability.Series.t()
  def series(metric, source, range, opts \\ [])

  def series(metric, source, seconds, opts) when is_integer(seconds) and seconds > 0 do
    now = Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)
    series(metric, source, {DateTime.add(now, -seconds), now}, opts)
  end

  def series(metric, source, {from, to}, _opts),
    do: Lagrange.Observability.Series.read(metric, source, {from, to})

  @doc "Each tag set's count of counter `metric` summed across every node between `from` and `to`."
  @spec totals(String.t(), {DateTime.t(), DateTime.t()}) :: [%{tags: map(), count: integer()}]
  defdelegate totals(metric, range), to: Lagrange.Observability.Series

  @doc "The event records of envelope kinds `kinds` sent between `from` and `to`, oldest first; `envelope: false` slims the envelope, `steps: :per_run` reads one `gate_step` per gate run."
  @spec events([String.t()], {DateTime.t(), DateTime.t()}, keyword()) ::
          [Lagrange.Observability.Records.event()]
  defdelegate events(kinds, range, opts \\ []), to: Lagrange.Observability.Records

  @doc "Per source and step, the `gate_step` records' outcomes, times and figures between `from` and `to` (kept to `repo` when set), and the failed ones newest first."
  @spec gate_steps({DateTime.t(), DateTime.t()}, String.t() | nil | {:except, [String.t()]}) :: %{
          steps: [map()],
          failed: [map()]
        }
  defdelegate gate_steps(range, repo), to: Lagrange.Observability.Records

  @doc "Each metric name's and event kind's record count and last time between `from` and `to`."
  @spec record_counts({DateTime.t(), DateTime.t()}) :: map()
  defdelegate record_counts(range), to: Lagrange.Observability.Records, as: :counts

  @doc "Each source's host name and repositories, from its records since `from`."
  @spec record_sources(DateTime.t()) :: map()
  defdelegate record_sources(from), to: Lagrange.Observability.Records, as: :sources

  @doc "Every objective's 30-day budget left and current burns, least left first."
  @spec objectives(keyword()) :: [map()]
  def objectives(opts \\ []) do
    now = Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)

    opts
    |> Keyword.get_lazy(:rules, &alert_rules/0)
    |> Enum.map(fn rule ->
      judged = Lagrange.Observability.Objectives.judge(rule, now)

      %{
        name: rule.name,
        objective: rule.objective,
        budget_left: Lagrange.Observability.Objectives.budget_left(rule, now),
        fast_burn: judged.fast_burn,
        slow_burn: judged.slow_burn,
        firing?: judged.firing?
      }
    end)
    |> Enum.sort_by(& &1.budget_left)
  end

  @doc "Firing alerts, then those resolved in the last `resolved_days:` (default 7)."
  @spec alerts(keyword()) :: [Alert.t()]
  def alerts(opts \\ []) do
    since = DateTime.add(DateTime.utc_now(), -Keyword.get(opts, :resolved_days, 7), :day)

    Alert
    |> Ash.Query.filter(state == :firing or resolved_at >= ^since)
    |> Ash.Query.sort(state: :asc, fired_at: :desc)
    |> Ash.read!(authorize?: false)
  end

  @doc "The node's observability processes: `Lagrange.Observability.Supervisor`."
  @spec child_spec(term()) :: Supervisor.child_spec()
  def child_spec(opts), do: Lagrange.Observability.Supervisor.child_spec(opts)

  @doc "The health figures at `now:`."
  @spec health(keyword()) :: Lagrange.Observability.Health.figures()
  def health(opts \\ []), do: Lagrange.Observability.Health.sweep(opts)

  @converged_kinds [:server, :loop_host]

  @doc """
  Makes the enrolled hosts match a converged inventory (`observability/FR-024`):
  each host not yet enrolled, or revoked, is enrolled and its new token
  returned; an enrolled host keeps its source and token; a server or loop
  host gone from `hosts` is revoked.
  """
  @spec converge_sources([%{name: String.t(), kind: atom(), owner: String.t()}]) :: %{
          enrolled: [{String.t(), String.t()}],
          kept: [String.t()],
          revoked: [String.t()]
        }
  def converge_sources(hosts) do
    active =
      Source
      |> Ash.Query.filter(is_nil(revoked_at))
      |> Ash.read!(authorize?: false)
      |> Map.new(&{&1.name, &1})

    names = MapSet.new(hosts, & &1.name)
    {kept, new} = Enum.split_with(hosts, &Map.has_key?(active, &1.name))

    enrolled =
      for host <- new do
        source = enroll_source!(host.name, host.kind, host.owner, authorize?: false)
        {host.name, source.__metadata__.token}
      end

    revoked =
      for {name, source} <- active,
          source.kind in @converged_kinds and not MapSet.member?(names, name) do
        revoke_source!(source, authorize?: false)
        name
      end

    %{enrolled: enrolled, kept: Enum.map(kept, & &1.name), revoked: Enum.sort(revoked)}
  end

  @doc """
  Merges the source named `from` into the one named `to`
  (`observability/FR-029`): its event rows move to `to`, skipping those
  `to` already holds, and `from` is revoked; its batches and rollups stay
  under it until they expire. A second run moves nothing and answers ok.
  """
  @spec merge_source(String.t(), String.t()) ::
          {:ok, %{moved: non_neg_integer(), skipped: non_neg_integer()}} | {:error, String.t()}
  def merge_source(from, to) when from == to, do: {:error, "a source cannot merge into itself"}

  def merge_source(from, to) do
    with {:ok, source} <- source_named(from),
         {:ok, target} <- source_named(to) do
      repo = Lagrange.Resource.repo()
      ids = [Ecto.UUID.dump!(source.id), Ecto.UUID.dump!(target.id)]

      repo.transaction(fn ->
        %{num_rows: moved} =
          repo.query!(
            """
            INSERT INTO observability_events
              (source_id, seq, event_id, kind, at, estimated, repo, change, task, lane, account,
               data, envelope)
            SELECT $2::uuid, seq, event_id, kind, at, estimated, repo, change, task, lane,
              account, data, envelope
            FROM observability_events WHERE source_id = $1::uuid
            ON CONFLICT (source_id, event_id) DO NOTHING
            """,
            ids,
            log: false
          )

        %{num_rows: held} =
          repo.query!("DELETE FROM observability_events WHERE source_id = $1::uuid", [hd(ids)],
            log: false
          )

        if is_nil(source.revoked_at), do: revoke_source!(source, actor: merge_actor())
        %{moved: moved, skipped: held - moved}
      end)
    end
  end

  defp source_named(name) do
    case Source |> Ash.Query.filter(name == ^name) |> Ash.read!(actor: merge_actor()) do
      [source] -> {:ok, source}
      [] -> {:error, "no source named #{name}"}
      _many -> {:error, "more than one source named #{name}"}
    end
  end

  defp merge_actor, do: %{id: :observability_merge, platform_admin?: true}

  @doc "`:online` or `:offline` for `source` at `now`."
  @spec source_status(Source.t(), DateTime.t()) :: :online | :offline
  defdelegate source_status(source, now \\ DateTime.utc_now()), to: Source, as: :status
end
