defmodule Gatehouse.Report do
  @moduledoc """
  The monthly gate report: per gate step over a window of catch-ledger rows
  and `gate_step` events, its catches, flakes, runs, seconds and proposed
  home, then the unenforced-rule count, the commit shares and the ledger's
  first date. It changes no gate (`verification/FR-079`).

  Within one lane, an unbroken run of `failed` or `warned` results of a step
  is one catch when the step next passes on another tree, one flake when it
  passes on a tree among the run's (or ends `environment`), and open when
  nothing follows in the window. A row or event with no lane or no tree
  counts one catch per `failed` or `warned` result (`verification/FR-1184`).

  A prepush or nightly step with two or more catches whose
  median seconds is no more than that of the slowest step of the gate one
  tier up is proposed for promotion there; a slower one stays, naming the
  seconds a promotion would add (`verification/FR-1185`).
  """

  alias Gatehouse.{Bookkeeping, Catches, Config, DocRules, Events, Friction, Gates}

  @window_days 56
  @demote %{"precommit" => "prepush", "prepush" => "nightly", "openspec.check" => "nightly"}
  @promote %{"prepush" => "precommit", "nightly" => "prepush"}
  @promote_catches 2
  @red ["failed", "warned"]
  @not_runs ["unaffected", "skipped", "cached", "earlier", "environment"]

  @type row :: %{
          time: DateTime.t(),
          gate: String.t(),
          step: String.t(),
          status: String.t(),
          seconds: float(),
          lane: String.t() | nil,
          tree: String.t() | nil
        }

  @doc """
  The rows of ledger `texts`, merged, and of `gate_step` `events`; a line
  that does not parse is skipped, and a ledger row is dropped when an event
  shares its time, gate and step.
  """
  @spec rows([String.t()], [map()]) :: [row()]
  def rows(texts, events \\ []) do
    from_events =
      for %{"kind" => "gate_step", "at" => at, "data" => data} = event <- events,
          %{"gate" => gate, "step" => step, "status" => status} <- [data],
          {:ok, time, _} <- [DateTime.from_iso8601(at)],
          do: %{
            time: time,
            gate: gate,
            step: step,
            status: status,
            seconds: (data["seconds"] || 0) / 1,
            lane: event["lane"],
            tree: data["tree"]
          }

    evented = MapSet.new(from_events, &{&1.time, &1.gate, &1.step})

    from_ledger =
      for text <- texts,
          line <- String.split(text, "\n", trim: true),
          [time, gate, step, status, seconds | _] <- [String.split(line, "\t")],
          {:ok, time, _} <- [DateTime.from_iso8601(time)],
          {seconds, _} <- [Float.parse(seconds)],
          not MapSet.member?(evented, {time, Events.key(gate), Events.key(step)}),
          do: %{
            time: time,
            gate: gate,
            step: step,
            status: status,
            seconds: seconds,
            lane: nil,
            tree: nil
          }

    from_ledger ++ from_events
  end

  @doc """
  Each `{gate, step}` with its catches, flakes, open runs, runs, seconds and
  proposal, sorted by the seconds a demotion would save. `guards` maps a step
  name to what it guards.
  """
  @spec proposals([row()], %{String.t() => atom()}, DateTime.t(), pos_integer()) :: [map()]
  def proposals(rows, guards, now, days \\ @window_days) do
    since = DateTime.add(now, -days, :day)

    rows
    |> Enum.group_by(&{&1.gate, &1.step})
    |> Enum.map(fn {{gate, step}, all} ->
      window = Enum.filter(all, &(DateTime.compare(&1.time, since) != :lt))
      first = all |> Enum.map(& &1.time) |> Enum.min(DateTime)
      {catches, flakes, open} = count(window)

      %{
        gate: gate,
        step: step,
        catches: catches,
        flakes: flakes,
        open: open,
        runs: Enum.count(window, &(&1.status not in @not_runs)),
        seconds: window |> Enum.map(& &1.seconds) |> Enum.sum(),
        median: window |> Enum.reject(&(&1.status in @not_runs)) |> median(),
        first: first
      }
    end)
    |> then(fn entries ->
      slowest =
        entries
        |> Enum.filter(& &1.median)
        |> Enum.group_by(& &1.gate, & &1.median)
        |> Map.new(fn {gate, medians} -> {gate, Enum.max(medians)} end)

      Enum.map(entries, &propose(&1, guards[&1.step], since, slowest))
    end)
    |> Enum.sort_by(&{if(&1.proposal == "stay", do: 1, else: 0), -&1.seconds, &1.gate, &1.step})
  end

  defp count(window) do
    {laned, loose} = Enum.split_with(window, &(&1.lane != nil and &1.tree != nil))
    loose = {Enum.count(loose, &(&1.status in @red)), 0, 0}

    laned
    |> Enum.group_by(& &1.lane)
    |> Enum.reduce(loose, fn {_lane, results}, totals ->
      results
      |> Enum.sort_by(& &1.time, DateTime)
      |> Enum.reduce({totals, nil}, &step_result/2)
      |> then(fn
        {{c, f, o}, nil} -> {c, f, o}
        {{c, f, o}, _trees} -> {c, f, o + 1}
      end)
    end)
  end

  defp step_result(%{status: status, tree: tree}, {totals, trees}) when status in @red,
    do: {totals, MapSet.put(trees || MapSet.new(), tree)}

  defp step_result(%{status: "ok", tree: tree}, {{c, f, o}, %MapSet{} = trees}) do
    if MapSet.member?(trees, tree), do: {{c, f + 1, o}, nil}, else: {{c + 1, f, o}, nil}
  end

  defp step_result(%{status: "environment"}, {{c, f, o}, %MapSet{}}), do: {{c, f + 1, o}, nil}
  defp step_result(_result, acc), do: acc

  defp median([]), do: nil

  defp median(rows) do
    sorted = rows |> Enum.map(& &1.seconds) |> Enum.sort()
    middle = div(length(sorted), 2)

    if rem(length(sorted), 2) == 1,
      do: Enum.at(sorted, middle),
      else: (Enum.at(sorted, middle - 1) + Enum.at(sorted, middle)) / 2
  end

  defp num(seconds) when seconds == trunc(seconds), do: trunc(seconds)
  defp num(seconds), do: Float.round(seconds / 1, 1)

  defp propose(entry, guard, since, slowest) do
    target = @promote[entry.gate]
    ceiling = slowest[target]

    proposal =
      cond do
        guard ->
          {"stay", "guards #{guard}"}

        entry.catches >= @promote_catches and ceiling != nil and entry.median <= ceiling ->
          {"promote to #{target}",
           "#{entry.catches} catches, median #{num(entry.median)} s, " <>
             "slowest #{target} step #{num(ceiling)} s"}

        entry.catches >= @promote_catches and ceiling != nil ->
          {"stay",
           "#{entry.catches} catches; promotion would add " <>
             "#{num(entry.median - ceiling)} s to #{target}"}

        entry.catches > 0 ->
          {"stay", "#{entry.catches} catches"}

        entry.flakes > 0 ->
          {"fix the flake", "#{entry.flakes} flakes, no catch"}

        DateTime.compare(entry.first, since) == :gt ->
          {"stay", "rows since #{Date.to_iso8601(DateTime.to_date(entry.first))}"}

        target = @demote[entry.gate] ->
          {"demote to #{target}", "no catch"}

        true ->
          {"delete", "no catch"}
      end

    Map.merge(entry, %{proposal: elem(proposal, 0), why: elem(proposal, 1)})
  end

  @doc """
  `{process_only, library, total}` over the non-merge commits of the last
  `days` at `root`: process-only when every path is under `openspec/` or
  `docs/` or is bookkeeping, library when `library?` holds for a path.
  """
  @spec shares(Path.t(), pos_integer(), (String.t() -> boolean()), (String.t() -> boolean())) ::
          {non_neg_integer(), non_neg_integer(), non_neg_integer()}
  def shares(root, days, bookkeeping?, library?) do
    {out, 0} =
      System.cmd(
        "git",
        ["log", "--no-merges", "--since=#{days} days ago", "--name-only", "--format=%x00"],
        cd: root
      )

    commits =
      out
      |> String.split("\0", trim: true)
      |> Enum.map(&String.split(&1, "\n", trim: true))
      |> Enum.reject(&(&1 == []))

    process =
      Enum.count(commits, fn paths ->
        Enum.all?(paths, &(String.starts_with?(&1, ["openspec/", "docs/"]) or bookkeeping?.(&1)))
      end)

    library =
      Enum.count(commits, fn paths ->
        Enum.any?(paths, library?)
      end)

    {process, library, length(commits)}
  end

  @doc "The report's text."
  @spec render([map()], keyword()) :: String.t()
  def render(proposals, facts) do
    header =
      "| Step | Gate | Catches | Runs | Seconds | Proposal | Flakes | Open |\n" <>
        "|---|---|---|---|---|---|---|---|\n"

    rows =
      for p <- proposals, into: "" do
        seconds = :erlang.float_to_binary(p.seconds / 1, decimals: 1)

        "| `#{p.step}` | #{p.gate} | #{p.catches} | #{p.runs} | #{seconds} | " <>
          "#{p.proposal} (#{p.why}) | #{p.flakes} | #{p.open} |\n"
      end

    {process, library, total} = facts[:shares]

    lines = [
      "Promotion: #{@promote_catches} or more catches and a median no more than " <>
        "the slowest step's median in the gate one tier up",
      "Unenforced rules: #{facts[:unenforced]}",
      "Commits over the window: #{total}; #{percent(process, total)} process-only, #{percent(library, total)} library",
      "Ledger since: #{facts[:since] || "no rows"}"
    ]

    header <> rows <> "\n" <> Enum.join(lines, "\n") <> "\n"
  end

  defp percent(_part, 0), do: "0%"
  defp percent(part, total), do: "#{round(part * 100 / total)}%"

  @doc """
  `mix gatehouse.report [--since DAYS] [LEDGER ...]`: the local ledger and
  any given ones. With `--friction` it is `Gatehouse.Friction.report/3`.
  """
  def main(argv, config \\ Config.read()) do
    if "--friction" in argv,
      do: friction(argv, config),
      else: gates_report(argv, config)
  end

  defp friction(argv, config) do
    fixes =
      for gate <- gates(config),
          step <- declared_steps(gate, config),
          into: %{},
          do: {"#{gate}/#{step.name}", Gates.fix_text(step.fix)}

    Config.root() |> Friction.report(argv, fixes) |> Mix.shell().info()
  end

  # A gates module that declares no `steps/1` names no fix lines (`verification/FR-9191`).
  defp declared_steps(gate, config) do
    module = Gates.module(config)

    if module == nil or function_exported?(module, :steps, 1),
      do: Gates.steps(gate, config),
      else: []
  end

  defp gates(config) do
    module = Gates.module(config)

    if module && function_exported?(module, :tables, 0),
      do: Enum.map(module.tables(), &elem(&1, 0)),
      else: [:precommit, :prepush]
  end

  defp gates_report(argv, config) do
    {opts, paths} = OptionParser.parse!(argv, strict: [since: :integer])
    days = Keyword.get(opts, :since, @window_days)
    root = Config.root()

    texts =
      for path <- Enum.reject([Catches.path(root) | paths], &is_nil/1),
          File.exists?(path),
          do: File.read!(path)

    rows = rows(texts, Events.read(root, kind: "gate_step"))

    guards =
      for gate <- gates(config),
          step <- Gates.steps(gate, config),
          step.guards,
          into: %{},
          do: {step.name, step.guards}

    settings = Bookkeeping.settings(root)

    facts = [
      unenforced: unenforced(root),
      shares:
        shares(root, days, &(Bookkeeping.kind(&1, settings) != nil), library?(root, config)),
      since: rows |> Enum.map(& &1.time) |> Enum.min(DateTime, fn -> nil end) |> since()
    ]

    rows
    |> proposals(guards, DateTime.utc_now(), days)
    |> render(facts)
    |> Mix.shell().info()
  end

  defp library?(root, config) do
    libs =
      for dir <- Path.wildcard(Path.join(root, config[:package_surface][:packages] || "")),
          do: Path.relative_to(dir, root) <> "/lib/"

    fn path -> String.starts_with?(path, libs) end
  end

  defp since(nil), do: nil
  defp since(time), do: time |> DateTime.to_date() |> Date.to_iso8601()

  defp unenforced(root) do
    {_problems, count} =
      DocRules.findings(
        DocRules.docs(root),
        DocRules.repo_known(root),
        DocRules.rule_pattern_of(root)
      )

    case DocRules.settings(root)[:unenforced] do
      nil ->
        "#{count}"

      file ->
        "#{count} (ceiling #{root |> Path.join(file) |> File.read!() |> DocRules.read_ceiling()})"
    end
  end
end
