if Code.ensure_loaded?(Gatehouse.Lessons) do
  defmodule Mix.Tasks.Lagrange.Lessons do
    use Boundary, classify_to: LagrangeGen
    @shortdoc "Promotes recurring failures to openspec/lessons.tsv and prints drafts"
    @moduledoc """
    Promotes the journal's recurring or costly signatures to
    `openspec/lessons.tsv` and prints each ledger signature, with a capped
    proposal draft for each `open` one that names no requirement
    (`verification/FR-1015`, `FR-1017`). `add` appends one row to the ledger
    (`verification/FR-1014`). It writes no other file in the tree and
    commits nothing.

        mix lagrange.lessons
        mix lagrange.lessons add SIGNATURE --source review|agent-correction|ci --cost MIN

    A signature is promoted at 3 journal rows or 30 minutes in all; a
    `guarded` one that fails again is promoted at once as `recurred`.
    `LAGRANGE_LESSONS_DRAFTS` sets the drafts a week (default 2). A
    signature naming `deps/lagrange` is a platform lesson, whose change
    belongs in Lagrange.
    A `slow:<path>` signature (`verification/FR-1150`) drafts a speed-up of
    that test file, naming its median, its budget and the kit's four helpers.
    """
    use Mix.Task

    alias Gatehouse.Lessons

    @sources ~w(review agent-correction ci)
    @count 3
    @minutes 30
    @drafts 2

    @impl Mix.Task
    def run(argv), do: run(argv, [])

    @doc false
    def run(argv, opts) do
      root = Keyword.get_lazy(opts, :root, &File.cwd!/0)
      Process.put({__MODULE__, :shell}, Keyword.get(opts, :shell, Mix.shell()))

      unless Lessons.enabled?(root),
        do: Mix.raise("lagrange.lessons: commit an empty openspec/lessons.tsv to keep lessons")

      case argv do
        ["add" | rest] -> add(root, rest, opts)
        [] -> report(root, opts)
        _ -> Mix.raise("usage: mix lagrange.lessons [add SIGNATURE --source S --cost MIN]")
      end
    end

    defp add(root, rest, opts) do
      {flags, args, _} = OptionParser.parse(rest, strict: [source: :string, cost: :integer])

      with [signature] <- args,
           source when source in @sources <- flags[:source],
           cost when is_integer(cost) and cost >= 0 <- flags[:cost] do
        signature = Lessons.scrub(signature, [root: root] ++ Keyword.take(opts, [:env]))
        env = Keyword.get_lazy(opts, :env, &System.get_env/0)
        identity = Lessons.identity(root, env)
        line = Lessons.line(now(opts), signature, source, cost, "-", "open", identity)
        Lessons.append(root, [line])
        shell().info("lagrange.lessons: #{source} row added: #{signature}")
      else
        _ ->
          Mix.raise(
            "usage: mix lagrange.lessons add SIGNATURE --source #{Enum.join(@sources, "|")} --cost MIN"
          )
      end
    end

    defp report(root, opts) do
      journal = Lessons.journal(root, Keyword.take(opts, [:dir]))
      ledger = Lessons.read(Lessons.ledger(root))
      promoted = promote(Lessons.read(journal), ledger)
      Lessons.append(root, Enum.map(promoted, &Lessons.row_line/1))

      lessons = summarize(ledger ++ promoted)
      Enum.each(lessons, &shell().info(summary(&1)))
      drafts(lessons, journal, [root: root] ++ opts)
    end

    defp promote(journal, ledger) do
      last = Map.new(ledger, &{&1.signature, &1})

      journal
      |> Enum.uniq_by(&{&1.date, &1.signature})
      |> Enum.group_by(& &1.signature)
      |> Enum.sort_by(fn {_sig, [first | _]} -> first.date end)
      |> Enum.flat_map(fn {sig, rows} ->
        case last[sig] do
          nil -> if earned?(rows), do: Enum.map(rows, &%{&1 | status: "open"}), else: []
          %{status: "guarded", date: date} -> recurred(rows, date)
          _held -> []
        end
      end)
    end

    defp earned?(rows), do: length(rows) >= @count or Enum.sum_by(rows, & &1.cost) >= @minutes

    defp recurred(rows, since) do
      case Enum.find(rows, &(&1.date > since)) do
        nil -> []
        row -> [%{row | status: "recurred"}]
      end
    end

    defp summarize(rows) do
      rows
      |> Enum.uniq_by(&{&1.date, &1.signature, &1.status})
      |> Enum.group_by(& &1.signature)
      |> Enum.map(fn {sig, group} ->
        counted = Enum.reject(group, &(&1.status == "guarded"))

        %{
          signature: sig,
          rows: counted,
          count: length(counted),
          cost: Enum.sum_by(counted, & &1.cost),
          status: List.last(group).status,
          requirement:
            group |> Enum.map(& &1.requirement) |> Enum.reject(&(&1 == "-")) |> List.last(),
          platform: String.contains?(sig, "deps/lagrange/"),
          first: hd(group).date
        }
      end)
      |> Enum.sort_by(&{&1.status != "recurred", &1.first})
    end

    defp summary(lesson) do
      [
        lesson.status,
        "#{lesson.count}x",
        "#{lesson.cost} min",
        lesson.requirement || "-",
        if(lesson.platform, do: "platform"),
        lesson.signature
      ]
      |> Enum.reject(&is_nil/1)
      |> Enum.join("  ")
    end

    defp drafts(lessons, journal, opts) do
      week = week(now(opts))
      path = if journal, do: Path.rootname(journal) <> ".drafts"
      drafted = for [^week, sig] <- record(path), into: MapSet.new(), do: sig
      cap = cap(Keyword.get_lazy(opts, :env, &System.get_env/0))

      wanted =
        for l <- lessons,
            l.status == "open" and is_nil(l.requirement),
            not MapSet.member?(drafted, l.signature),
            do: l

      {now, later} = Enum.split(wanted, max(cap - MapSet.size(drafted), 0))
      speed = speed(Keyword.fetch!(opts, :root), opts)
      Enum.each(now, &shell().info(draft(&1, speed)))

      for l <- later,
          do: shell().info("no draft this week (cap #{cap}): #{l.signature}")

      if path, do: Lessons.write(path, for(l <- now, do: "#{week}\t#{l.signature}\n"))
    end

    defp record(nil), do: []

    defp record(path) do
      case File.read(path) do
        {:ok, text} ->
          for line <- String.split(text, "\n", trim: true), do: String.split(line, "\t")

        _ ->
          []
      end
    end

    defp cap(env) do
      case Integer.parse(env["LAGRANGE_LESSONS_DRAFTS"] || "") do
        {n, ""} when n >= 0 -> n
        _ -> @drafts
      end
    end

    defp draft(lesson, speed) do
      home =
        if lesson.platform,
          do: "\nPlatform lesson: this change belongs in Lagrange, not the product.\n",
          else: ""

      rows = Enum.map_join(lesson.rows, "\n", &"- #{&1.date} #{&1.source}, #{&1.cost} min")

      """

      ## Draft: #{lesson.signature}
      #{home}
      ## Why

      `#{lesson.signature}` has #{lesson.count} rows, #{lesson.cost} minutes in all:

      #{rows}

      ## What Changes

      #{String.trim_trailing(change(lesson.signature, speed))}
      """
    end

    defp change("slow:" <> path, speed) do
      {median, budget} = speed.(path)

      """
      - Make `#{path}` faster: its median is #{median} against a budget of #{budget} ms.
        Wait with `Within.until/2`, build shared fixtures with `Fixtures.once/2`, run it
        `async: true`, or open one `Converged` container
        (docs/agents/testing-tiers.md#speed); or give it a `slow:` reason.
      """
    end

    defp change(_signature, _speed) do
      """
      - A requirement that rules this failure out, with its check: a lint, a test, a gate
        step or a generator, never a Markdown file. Name the signature, the requirement
        and the check under `lessons:` in the change's `contract.yaml`.
      """
    end

    # A test file's recorded median and its budget (`testing/FR-1102`), read only when
    # a `slow` draft prints. `store:` names the durations store.
    defp speed(root, opts) do
      fn path ->
        store = Keyword.get_lazy(opts, :store, fn -> Gatehouse.Tests.Store.default(root) end)
        durations = Gatehouse.Tests.Store.durations(store, :plain)

        {dir, file} =
          case String.split(path, "/test/", parts: 2) do
            [suite, rest] -> {Path.join(root, suite), "test/" <> rest}
            [_] -> {root, path}
          end

        median =
          case durations[path] do
            nil -> "not recorded"
            ms -> "#{ms} ms"
          end

        {median, Gatehouse.Tests.Speed.file_budget(dir, file)}
      end
    end

    defp week(at) do
      {year, week} = :calendar.iso_week_number(DateTime.to_date(at) |> Date.to_erl())
      "#{year}-W#{String.pad_leading(Integer.to_string(week), 2, "0")}"
    end

    defp now(opts), do: Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)

    defp shell, do: Process.get({__MODULE__, :shell}, Mix.shell())
  end
end
