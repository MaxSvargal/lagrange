defmodule Gatehouse.Report do
  @moduledoc """
  The monthly gate report: per gate step over a window of catch-ledger rows,
  its catches, runs, seconds and proposed home, then the unenforced-rule
  count, the commit shares and the ledger's first date. It changes no gate
  (`verification/FR-079`).
  """

  alias Gatehouse.{Bookkeeping, Catches, Config, DocRules, Friction, Gates}

  @window_days 56
  @demote %{"precommit" => "prepush", "prepush" => "nightly", "openspec.check" => "nightly"}

  @type row :: %{
          time: DateTime.t(),
          gate: String.t(),
          step: String.t(),
          status: String.t(),
          seconds: float()
        }

  @doc "The rows of ledger `texts`, merged; a line that does not parse is skipped."
  @spec rows([String.t()]) :: [row()]
  def rows(texts) do
    for text <- texts,
        line <- String.split(text, "\n", trim: true),
        [time, gate, step, status, seconds | _] <- [String.split(line, "\t")],
        {:ok, time, _} <- [DateTime.from_iso8601(time)],
        {seconds, _} <- [Float.parse(seconds)],
        do: %{time: time, gate: gate, step: step, status: status, seconds: seconds}
  end

  @doc """
  Each `{gate, step}` with its catches, runs, seconds and proposal, sorted by
  the seconds a demotion would save. `guards` maps a step name to what it
  guards.
  """
  @spec proposals([row()], %{String.t() => atom()}, DateTime.t(), pos_integer()) :: [map()]
  def proposals(rows, guards, now, days \\ @window_days) do
    since = DateTime.add(now, -days, :day)

    rows
    |> Enum.group_by(&{&1.gate, &1.step})
    |> Enum.map(fn {{gate, step}, all} ->
      window = Enum.filter(all, &(DateTime.compare(&1.time, since) != :lt))
      first = all |> Enum.map(& &1.time) |> Enum.min(DateTime)

      %{
        gate: gate,
        step: step,
        catches: Enum.count(window, &(&1.status in ["failed", "warned"])),
        runs: Enum.count(window, &(&1.status not in ["unaffected", "skipped", "cached"])),
        seconds: window |> Enum.map(& &1.seconds) |> Enum.sum(),
        first: first
      }
      |> propose(guards[step], since)
    end)
    |> Enum.sort_by(&{if(&1.proposal == "stay", do: 1, else: 0), -&1.seconds, &1.gate, &1.step})
  end

  defp propose(entry, guard, since) do
    proposal =
      cond do
        guard ->
          {"stay", "guards #{guard}"}

        entry.catches > 0 ->
          {"stay", "#{entry.catches} catches"}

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
    header = "| Step | Gate | Catches | Runs | Seconds | Proposal |\n|---|---|---|---|---|---|\n"

    rows =
      for p <- proposals, into: "" do
        seconds = :erlang.float_to_binary(p.seconds / 1, decimals: 1)

        "| `#{p.step}` | #{p.gate} | #{p.catches} | #{p.runs} | #{seconds} | #{p.proposal} (#{p.why}) |\n"
      end

    {process, library, total} = facts[:shares]

    lines = [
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
          step <- Gates.steps(gate, config),
          into: %{},
          do: {"#{gate}/#{step.name}", Gates.fix_text(step.fix)}

    Config.root() |> Friction.report(argv, fixes) |> Mix.shell().info()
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

    rows = rows(texts)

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
