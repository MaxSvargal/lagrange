defmodule Lagrange.Loop.HealthPass.Slo do
  @moduledoc """
  The host SLOs of the health pass (`coding-loop/FR-1914`), each one number
  read from records the platform already keeps and one bound: the longest
  green-to-landed lead of the last 24 h, the age of the oldest train entry,
  how long the check host got no gate while this host's start floor held
  turns back, each repository's steward answers in 24 h and the sessions
  with no event for an hour. The free disk SLO is the disk floor of
  `coding-loop/FR-1659`. A number over its bound is the finding `slo:NAME`.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Gatehouse.OpenSpec.Land.Store
  alias Lagrange.Loop.Git
  alias Lagrange.Loop.Store.{Event, Hold, TaskRun}

  @day 86_400

  @bounds [
    green_to_landed_s: 7200,
    oldest_queued_s: 7200,
    check_host_idle_s: 1800,
    steward_answers: 1,
    stuck_sessions: 0
  ]

  @stuck_s 3600

  @doc "Each SLO's bound: the most it may be, or for `steward_answers` the fewest."
  @spec bounds() :: keyword(non_neg_integer())
  def bounds, do: @bounds

  @doc "The SLO findings at `now`, read from the loop database, the land stores and the steward log `log`."
  @spec findings(Path.t(), DateTime.t()) :: [map()]
  def findings(log, now), do: log |> values(now) |> breaches()

  @doc "Each SLO's current value, `nil` where no record holds it; answers are per repository."
  @spec values(Path.t(), DateTime.t()) :: keyword()
  def values(log, now) do
    roots = roots()
    stores = for root <- roots, dir = store(root), do: dir
    entries = Enum.flat_map(stores, &Store.entries/1)
    outcomes = Enum.flat_map(stores, &Store.outcomes(&1, 500))

    text =
      case File.read(log),
        do: (
          {:ok, t} -> t
          _ -> ""
        )

    [
      green_to_landed_s: green_to_landed(outcomes, now),
      oldest_queued_s: oldest_queued(entries, now),
      check_host_idle_s: check_host_idle(load_holds(), remote_gates(now), now),
      steward_answers: steward_answers(text, now),
      stuck_sessions: stuck(running(), now)
    ]
  end

  @doc "The longest `lead_s` of the landings of the 24 h before `now`."
  @spec green_to_landed([map()], DateTime.t()) :: non_neg_integer() | nil
  def green_to_landed(outcomes, now) do
    leads =
      for %{"outcome" => "landed", "lead_s" => s, "time" => t} when is_integer(s) <- outcomes,
          at = parse(t),
          at && DateTime.diff(now, at) <= @day,
          do: s

    Enum.max(leads, fn -> nil end)
  end

  @doc "The age in seconds of the oldest queued train entry."
  @spec oldest_queued([map()], DateTime.t()) :: non_neg_integer() | nil
  def oldest_queued(entries, now) do
    entries
    |> Enum.map(&parse(&1["queued"]))
    |> Enum.reject(&is_nil/1)
    |> Enum.map(&DateTime.diff(now, &1))
    |> Enum.max(fn -> nil end)
  end

  @doc """
  How long, in seconds, this host's open load hold (`coding-loop/FR-1922`)
  has held turns back while no gate ran on the check host: from the later of
  the hold's start and the newest remote gate run. `nil` with no open hold.
  """
  @spec check_host_idle([DateTime.t()], [DateTime.t()], DateTime.t()) :: non_neg_integer() | nil
  def check_host_idle([], _gates, _now), do: nil

  def check_host_idle(holds, gates, now) do
    from = Enum.max([Enum.min(holds, DateTime) | gates], DateTime)
    max(DateTime.diff(now, from), 0)
  end

  @doc """
  Each repository the steward's decision log `text` names, with its `ok`
  results in the 24 h before `now`, checkout rows aside.
  """
  @spec steward_answers(String.t(), DateTime.t()) :: %{String.t() => non_neg_integer()}
  def steward_answers(text, now) do
    for line <- String.split(text, "\n"),
        [at, _, repo, what | _] <- [String.split(line, "\t")],
        %DateTime{} = t <- [parse(at)],
        reduce: %{} do
      acc ->
        ok? =
          DateTime.diff(now, t) <= @day and String.starts_with?(what, "result ") and
            not String.starts_with?(what, "result checkout:") and what =~ ": ok"

        Map.update(acc, repo, if(ok?, do: 1, else: 0), &(&1 + if(ok?, do: 1, else: 0)))
    end
  end

  @doc "The running sessions whose newest record (`{id, at}`) is over an hour before `now`."
  @spec stuck([{String.t(), DateTime.t()}], DateTime.t()) :: non_neg_integer()
  def stuck(runs, now), do: Enum.count(runs, fn {_, at} -> DateTime.diff(now, at) > @stuck_s end)

  @doc "The findings of `values` over their bounds."
  @spec breaches(keyword()) :: [map()]
  def breaches(values) do
    Enum.flat_map(values, fn
      {:steward_answers, per_repo} ->
        for {repo, n} <- Enum.sort(per_repo), n < @bounds[:steward_answers] do
          finding(
            "steward_answers:" <> repo,
            "the steward gave #{repo} #{n} answers in 24 h, under the bound of #{@bounds[:steward_answers]}",
            "the steward's decision log",
            "read the steward's rows for #{repo}: its checkout, its policy entries or its runner"
          )
        end

      {name, value} when is_integer(value) ->
        if value > @bounds[name], do: [breach(name, value)], else: []

      {_name, nil} ->
        []
    end)
  end

  defp breach(:green_to_landed_s, v),
    do:
      finding(
        "green_to_landed",
        "a landing of the last 24 h waited #{v} s from its green to landed, over its bound of #{@bounds[:green_to_landed_s]} s",
        "the land stores' outcome logs (lead_s)",
        "read `mix gatehouse.openspec.land --status`: the lander, a red train or a held queue"
      )

  defp breach(:oldest_queued_s, v),
    do:
      finding(
        "oldest_queued",
        "the oldest train entry has waited #{v} s, over its bound of #{@bounds[:oldest_queued_s]} s",
        "the land stores' queue entries",
        "read `mix gatehouse.openspec.land --status` and land or return the oldest entry"
      )

  defp breach(:check_host_idle_s, v),
    do:
      finding(
        "check_host_idle",
        "turns waited #{v} s on this host's load while no gate ran on the check host, over its bound of #{@bounds[:check_host_idle_s]} s",
        "loop database holds load:* and gate_run events routed remote",
        "read the check host's seats and the gate route of the last runs; this host runs work the check host should"
      )

  defp breach(:stuck_sessions, v),
    do:
      finding(
        "stuck_sessions",
        "#{v} running sessions wrote no record for over #{@stuck_s} s, over the bound of #{@bounds[:stuck_sessions]}",
        "loop database task_runs in state running and their events",
        "read `mix lagrange.loop status` and stop or resume each stuck run"
      )

  defp finding(key, cause, evidence, act),
    do: %{key: "slo:" <> key, cause: cause, evidence: evidence, act: act}

  defp roots do
    TaskRun |> Ash.read!() |> Enum.map(& &1.repo_root) |> Enum.uniq() |> Enum.sort()
  end

  defp store(root) do
    with true <- File.dir?(root),
         {:ok, common} <-
           Git.run(root, ["rev-parse", "--path-format=absolute", "--git-common-dir"]) do
      Path.join([common, "lagrange", "land"])
    else
      _ -> nil
    end
  end

  defp load_holds do
    for h <- Hold |> Ash.Query.for_read(:active) |> Ash.read!(),
        String.starts_with?(h.target, "load:"),
        do: h.inserted_at
  end

  defp remote_gates(now) do
    since = DateTime.add(now, -@day)

    for %{data: %{"route" => %{"place" => "remote"}}} = e <-
          Event |> Ash.Query.filter(kind == "gate_run" and inserted_at >= ^since) |> Ash.read!(),
        do: e.inserted_at
  end

  defp running do
    runs = TaskRun |> Ash.Query.filter(state == :running) |> Ash.read!()
    ids = Enum.map(runs, & &1.id)

    last =
      Event
      |> Ash.Query.filter(task_run_id in ^ids)
      |> Ash.read!()
      |> Enum.reduce(%{}, fn e, acc ->
        Map.update(acc, e.task_run_id, e.inserted_at, &Enum.max([&1, e.inserted_at], DateTime))
      end)

    for r <- runs, do: {r.id, Map.get(last, r.id, r.inserted_at)}
  end

  defp parse(nil), do: nil

  defp parse(text) do
    case DateTime.from_iso8601(text) do
      {:ok, at, _} -> at
      _ -> nil
    end
  end
end
