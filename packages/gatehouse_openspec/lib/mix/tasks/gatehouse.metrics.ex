defmodule Mix.Tasks.Gatehouse.Metrics do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Prints the weekly cost, speed and quality report against its targets"
  @moduledoc """
  The weekly report of `verification/FR-1130` to `FR-1134`: the
  north-star, the guardrails against the `metrics_targets` file, four
  weeks of trends, the lane, wait, reliability, review, cost and defect
  tables, and a data-quality line. It exits 0 whatever the figures and
  appends a `metrics_week` event to each checkout's events. It also lists
  the ten test files with the largest run time in the week, from the
  checkout's durations store or `--store PATH` (`verification/FR-1150`).

      mix gatehouse.metrics [--week 2026-W45] [--repo PATH]... [--base REF]
                            [--no-ingest] [--write] [--json] [--targets PATH]
                            [--store PATH]
      mix gatehouse.metrics --raise METRIC VALUE --change NAME

  Before computing it ingests the agent sessions and compacts the events
  of each checkout unless `--no-ingest`. `--write` moves a target only to
  a stricter value all four weeks met; `--raise` loosens one for a change;
  `--json` prints the figures as one JSON object instead of the text.
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.Metrics
  alias Gatehouse.OpenSpec.Metrics.{History, Report, Slow, Targets}

  @switches [
    week: :string,
    repo: :keep,
    base: :string,
    ingest: :boolean,
    write: :boolean,
    json: :boolean,
    targets: :string,
    raise: :string,
    change: :string,
    store: :string
  ]

  @impl Mix.Task
  def run(args) do
    {opts, rest, invalid} = OptionParser.parse(args, strict: @switches)
    if invalid != [], do: Mix.raise("metrics: unknown option #{elem(hd(invalid), 0)}")
    root = Gatehouse.Config.root()
    path = Path.expand(opts[:targets] || Targets.path(root))

    case {opts[:raise], rest} do
      {nil, []} ->
        report(opts, root, path)

      {metric, [value]} when is_binary(metric) ->
        loosen(path, metric, value, opts[:change])

      _ ->
        Mix.raise(
          "usage: mix gatehouse.metrics [--week W] [--repo PATH]... | --raise M V --change C"
        )
    end
  end

  defp loosen(path, metric, value, change) do
    case Targets.loosen(Targets.read(path), metric, value, change) do
      {:ok, targets} ->
        Targets.write(path, targets)
        Mix.shell().info("metrics: #{metric} target #{value}, owner #{change}")

      {:error, line} ->
        Mix.raise(line)
    end
  end

  defp report(opts, root, path) do
    windows = windows(opts[:week])
    repos = Keyword.get_values(opts, :repo) |> Enum.map(&Path.expand/1)
    repos = if repos == [], do: [root], else: repos
    if opts[:ingest] != false, do: Enum.each(repos, &ingest/1)
    computed = Enum.map(repos, &compute(&1, opts, windows))
    targets = Targets.read(path)
    total = computed |> Enum.map(& &1.weeks) |> Enum.zip_with(&Report.total/1)

    report = %{
      week: label(List.last(windows)),
      labels: Enum.map(windows, &label/1),
      repos: computed,
      total: total,
      data: Report.data_total(Enum.map(computed, & &1.data)),
      unparsed: nil,
      targets: targets
    }

    if opts[:json],
      do: Mix.shell().info(JSON.encode!(Report.json(report))),
      else: Enum.each(Report.lines(report), &Mix.shell().info(&1))

    Enum.each(computed, &record(&1, report.week, List.last(windows)))
    if opts[:write], do: write(path, targets, total)
  end

  defp compute(root, opts, windows) do
    base = opts[:base] || Gatehouse.Base.ref(root)
    since = hd(windows).from

    history =
      case History.read(root, base, since: since) do
        {:ok, history} ->
          history

        {:error, line} ->
          Mix.shell().error("metrics: #{root}: #{line}")
          []
      end

    events = Gatehouse.Events.decode(root)
    inputs = %{events: events, history: history, changes: History.changes(root)}
    slow = slow(root, opts[:store], List.last(windows))
    figures = Enum.map(windows, &Metrics.week(inputs, &1))

    %{
      root: root,
      name: Path.basename(root),
      weeks: Enum.map(figures, &Report.summary/1),
      figures: List.last(figures),
      data: Report.data(events, List.last(windows)),
      slow: Slow.table(slow),
      slow_files: slow,
      slow_before: slow_before(events, label(Enum.at(windows, -2)))
    }
  end

  defp slow(root, store, window) do
    store = store || Gatehouse.Tests.Store.default(root)
    Slow.files(root, Slow.runs(Path.expand(store), window))
  end

  defp slow_before(events, week) do
    for %{"kind" => "metrics_week", "data" => %{"week" => ^week} = data} <- events,
        path <- List.wrap(data["slow_over"]),
        into: MapSet.new(),
        do: path
  end

  defp ingest(root) do
    with {:error, line} <- Gatehouse.OpenSpec.Sessions.ingest(root, env: System.get_env()),
         do: Mix.shell().error(line)

    with {:error, line} <- Gatehouse.Events.compact(root), do: Mix.shell().error(line)
  end

  defp record(repo, week, window) do
    Slow.note(repo.root, repo.slow_files, repo.slow_before, window)
    summary = List.last(repo.weeks)

    data =
      summary
      |> Report.numbers()
      |> Map.merge(%{
        "week" => week,
        "landings" => summary.landings,
        "accepted" => summary.accepted,
        "defects" => summary.defects,
        "usd" => summary.usd,
        "unpriced" => summary.unpriced,
        "slow_over" => Slow.over(repo.slow_files)
      })

    with {:error, line} <-
           Gatehouse.Events.append(repo.root, "metrics_week", data, source: "metrics"),
         do: Mix.shell().error(line)
  end

  defp write(path, targets, total) do
    {targets, moved} = Targets.tighten(targets, Enum.map(total, &Report.values/1))
    Targets.write(path, targets)
    Mix.shell().info("metrics: targets tightened: #{Enum.join(moved, ", ")}")
  end

  defp windows(week) do
    monday =
      if week, do: monday(week), else: Date.add(Date.beginning_of_week(Date.utc_today()), -7)

    for back <- 3..0//-1 do
      from = Date.add(monday, -7 * back)
      %{from: midnight(from), to: midnight(Date.add(from, 7))}
    end
  end

  defp monday(week) do
    with [year, number] <- String.split(week, "-W"),
         {year, ""} <- Integer.parse(year),
         {number, ""} when number in 1..53 <- Integer.parse(number) do
      Date.new!(year, 1, 4) |> Date.beginning_of_week() |> Date.add((number - 1) * 7)
    else
      _ -> Mix.raise("metrics: --week takes YYYY-Www, not #{week}")
    end
  end

  defp midnight(date), do: DateTime.new!(date, ~T[00:00:00], "Etc/UTC")

  defp label(%{from: from}) do
    {year, week} = :calendar.iso_week_number(Date.to_erl(DateTime.to_date(from)))
    "#{year}-W#{String.pad_leading(Integer.to_string(week), 2, "0")}"
  end
end
