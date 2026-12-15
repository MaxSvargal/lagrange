defmodule Gatehouse.OpenSpec.Debt do
  @moduledoc """
  The repository's debt ledger, computed from its sources at each read
  (`testing/FR-1439`): quarantine tags, skip tags, TODO comments and check
  exclusions (`Gatehouse.DebtMarkers`), rows of `debt: true` ratchet files,
  blocked and measurement tasks of approved changes, open `park` events,
  test files over the slow threshold, pins behind their upstream checkout,
  and the manual rows of `openspec: [debt: [ledger:]]`. A manual row whose
  `where` a source also yields names that entry in `duplicate_of`.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Bookkeeping, DebtMarkers}
  alias Gatehouse.DebtMarkers.Annotation
  alias Gatehouse.OpenSpec.{Metadata, Tasks, Tier}
  alias Gatehouse.Tests.{Quarantine, TimeCeiling}

  @defaults [budget: nil, slow_ms: 10_000, default_days: 30, ledger: nil, pins: []]
  @quarantine_days 14
  @approved ["approved", "in-progress"]
  @name ~r/^\s*(?:test|describe)\s+"((?:[^"\\]|\\.)*)"/

  @type entry :: %{
          id: String.t(),
          what: String.t(),
          where: String.t(),
          origin: String.t(),
          metric: String.t(),
          cost: non_neg_integer(),
          expiry: Date.t() | nil,
          closing: String.t() | nil,
          duplicate_of: String.t() | nil
        }

  @doc """
  The `openspec: [debt:]` keys of the project at `root`: `budget` (entries
  accepted, nil for none), `slow_ms` (10000), `default_days` (30),
  `ledger` (the manual TSV's path) and `pins` (`[{dep, checkout}]`).
  """
  @spec settings(Path.t()) :: keyword()
  def settings(root),
    do: Keyword.validate!(Gatehouse.OpenSpec.settings(root)[:debt] || [], @defaults)

  @doc "Every entry of the ledger of the checkout at `root`. `now:` dates the parked ages."
  @spec entries(Path.t(), keyword()) :: [entry()]
  def entries(root, opts \\ []) do
    settings = settings(root)
    changes = Path.join(root, Gatehouse.OpenSpec.settings(root)[:root] <> "/changes")
    suites = Quarantine.suites(root)

    found =
      quarantine(root, suites, changes) ++
        markers(root, changes) ++
        ratchet(root, changes) ++
        tasks(changes) ++
        parked(root, Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)) ++
        slow(root, suites, settings[:slow_ms]) ++ pins(root, settings[:pins])

    found ++ manual(root, settings[:ledger], found)
  end

  defp quarantine(root, suites, changes) do
    for suite <- suites, tag <- Quarantine.tags(Path.join(root, suite)) do
      what = Enum.map_join(tag.tests, ", ", & &1.name)
      where = under(suite, tag.file)

      entry("quarantine", blank(what, where), "#{where}:#{tag.line}", "unguarded_tests", 1,
        expiry: tag.date && Date.add(tag.date, @quarantine_days),
        closing: closing(changes, tag.owner)
      )
    end
  end

  defp markers(root, changes) do
    for file <- Gatehouse.SourceRules.listed(root, ["**/*.ex", "**/*.exs"], excluded: true),
        {:ok, text} <- [File.read(Path.join(root, file))],
        String.contains?(text, ["TODO", "FIXME", "XXX", "HACK", "skip", "credo:", "nowarn"]),
        lines = String.split(text, "\n"),
        {line, n} <- Enum.with_index(lines, 1),
        {origin, what} <- [DebtMarkers.marker(line)] do
      annotation = Annotation.at(lines, n) || %{}

      entry(
        to_string(origin),
        marker_what(origin, what, line, lines, n, file),
        "#{file}:#{n}",
        marker_metric(origin),
        1,
        expiry: annotation[:date],
        closing: annotation[:closing] && closing(changes, annotation.closing)
      )
    end
  end

  defp marker_metric(:skip), do: "unguarded_tests"
  defp marker_metric(:todo), do: "todos"
  defp marker_metric(:exclusion), do: "exclusions"

  defp marker_what(:skip, _what, line, lines, n, file) do
    if line =~ ~r/@moduletag/,
      do: file,
      else: Enum.find_value(Enum.drop(lines, n), file, &name/1)
  end

  defp marker_what(_origin, what, line, _lines, _n, _file), do: blank(what, String.trim(line))

  defp name(line) do
    case Regex.run(@name, line, capture: :all_but_first) do
      [name] -> name
      nil -> nil
    end
  end

  defp ratchet(root, changes) do
    settings = Bookkeeping.settings(root)

    for path <- Bookkeeping.Debt.tracked(root, settings),
        Bookkeeping.ratchet(path, settings)[:debt] == true,
        {:ok, text} <- [File.read(Path.join(root, path))],
        {n, row} <- Bookkeeping.numbered(Bookkeeping.kind(path, settings) || :register, text),
        row.forced == nil do
      entry("ratchet", row.key, "#{path}:#{n}", "ratchet_rows", 1,
        expiry: date(row.until),
        closing: closing(changes, row.owner)
      )
    end
  end

  defp tasks(changes) do
    for dir <- changes |> Path.join("*") |> Path.wildcard() |> Enum.sort(),
        Path.basename(dir) != "archive",
        status(dir) in @approved,
        {:ok, text} <- [File.read(Path.join(dir, "tasks.md"))],
        task <- Tasks.parse(text),
        task.box != :ticked and task.id != nil,
        {origin, metric} <- task_origins(task.text) do
      change = Path.basename(dir)
      entry(origin, task_what(task.text), "#{change}/#{task.id}", metric, 1, closing: change)
    end
  end

  defp status(dir) do
    with {:ok, text} <- File.read(Path.join(dir, ".openspec.yaml")),
         {:ok, metadata} <- Metadata.parse(text),
         do: Metadata.text(metadata, "status"),
         else: (_ -> nil)
  end

  defp task_origins(text) do
    [
      text =~ ~r/(?:^|\s)Blocked:/ && {"deferred", "blocked_tasks"},
      String.starts_with?(Tier.no_behavior(text) || "", "measurement") &&
        {"measurement", "open_measurements"}
    ]
    |> Enum.filter(& &1)
  end

  defp task_what(text) do
    text |> String.replace(~r/\s*\{[a-z_-]+:[^}]*\}/, "") |> String.slice(0, 120) |> String.trim()
  end

  defp parked(root, now) do
    last =
      for event <- Gatehouse.Events.read(root),
          event["kind"] in ["park", "loop_outcome"],
          is_binary(event["change"]) and is_binary(event["task"]),
          reduce: %{} do
        acc -> Map.put(acc, {event["change"], event["task"]}, event)
      end

    last
    |> Enum.sort()
    |> Enum.flat_map(fn
      {{change, task}, %{"kind" => "park", "at" => at}} ->
        hours =
          case DateTime.from_iso8601(at) do
            {:ok, at, _} -> max(div(DateTime.diff(now, at), 3600), 0)
            _ -> 0
          end

        [
          entry("parked", "task #{task}", "#{change}/#{task}", "parked_hours", hours,
            closing: change
          )
        ]

      _ ->
        []
    end)
  end

  defp slow(root, suites, threshold) do
    for suite <- suites,
        {path, ms} <- Enum.sort(TimeCeiling.medians(Path.join(root, suite))),
        ms > threshold do
      where = under(suite, path)
      entry("slow_test", where, where, "slow_ms", ms - threshold)
    end
  end

  defp pins(_root, []), do: []

  defp pins(root, pins) do
    lock = Mix.Dep.Lock.read(Path.join(root, "mix.lock"))

    for {dep, checkout} <- pins,
        {:git, _url, ref, _opts} <- [Map.get(lock, dep)],
        {out, 0} <-
          [
            System.cmd("git", ["rev-list", "--count", ref <> "..HEAD"],
              cd: Path.expand(checkout, root),
              stderr_to_stdout: true
            )
          ],
        {count, _} <- [Integer.parse(out)],
        count > 0 do
      entry("pin", to_string(dep), "mix.lock", "commits_behind", count)
    end
  end

  defp manual(_root, nil, _found), do: []

  defp manual(root, ledger, found) do
    by_where = Enum.reduce(found, %{}, &Map.put_new(&2, &1.where, &1.id))

    case File.read(Path.join(root, ledger)) do
      {:ok, text} ->
        for line <- String.split(text, "\n"),
            String.trim(line) != "" and not String.starts_with?(line, "#"),
            [what, where, metric, cost | rest] <- [String.split(line, "\t") ++ ["", ""]] do
          [expiry, closing | _] = rest

          %{
            entry("manual", what, where, metric, count(cost),
              expiry: date(expiry),
              closing: blank(String.trim(closing), nil)
            )
            | duplicate_of: by_where[where]
          }
        end

      {:error, _} ->
        []
    end
  end

  defp entry(origin, what, where, metric, cost, opts \\ []) do
    %{
      id: id(origin, where, what),
      what: what,
      where: where,
      origin: origin,
      metric: metric,
      cost: cost,
      expiry: opts[:expiry],
      closing: opts[:closing],
      duplicate_of: nil
    }
  end

  defp id(origin, where, what) do
    :sha256
    |> :crypto.hash(Enum.join([origin, where, what], "\t"))
    |> Base.encode16(case: :lower)
    |> binary_part(0, 12)
  end

  defp closing(_changes, "@" <> _ = handle), do: handle

  defp closing(changes, owner) when is_binary(owner) do
    if owner =~ ~r/\A[a-z0-9][a-z0-9-]*\z/ and File.dir?(Path.join(changes, owner)),
      do: owner
  end

  defp closing(_changes, _owner), do: nil

  defp date(nil), do: nil

  defp date(text) do
    case Date.from_iso8601(String.trim(text)) do
      {:ok, date} -> date
      {:error, _} -> nil
    end
  end

  defp count(text) do
    case Integer.parse(String.trim(text)) do
      {n, _} when n >= 0 -> n
      _ -> 1
    end
  end

  defp blank("", default), do: default
  defp blank(text, _default), do: text

  defp under(suite, path) when suite in [".", ""], do: path
  defp under(suite, path), do: Path.join(suite, path)
end
