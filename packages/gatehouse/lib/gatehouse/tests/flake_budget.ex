defmodule Gatehouse.Tests.FlakeBudget do
  @moduledoc """
  The flake budget (`testing/FR-916`): reads `gatehouse/flakes.tsv`, drops
  rows older than 14 days, and finds the tests and workers with two or more
  rows on their file's current blob. A lane run in which three or more tests
  passed on retry is a burst and charges no test. In `prepush` an over-budget
  entry fails only when the push touches it or its rows were recorded on the
  pushing branch; otherwise it is reported. `GATEHOUSE_FLAKE_BUDGET=off`
  turns every failure into a report.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{AtomicFile, Catches}
  alias Gatehouse.Tests.{Affected, Closure, Quarantine, Store}

  @window_days 14
  @budget 2
  @burst 3

  @doc """
  `{failing, reported}` lines for the ledger of `root`. Options: `gate:`
  `:precommit | :prepush`, `now:`, `branch:`, `changed:` (root-relative
  files), `closure:` (`file -> files`), `blob:` (`file -> blob`),
  `quarantined:` (`file, name -> boolean`), `off:`.
  """
  @spec check(Path.t(), keyword()) :: {[String.t()], [String.t()]}
  def check(root, opts \\ []) do
    now = Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)

    case Catches.path(root, "flakes.tsv") do
      nil -> {[], []}
      path -> path |> read(now) |> judge(root, opts)
    end
  end

  defp read(path, now) do
    case File.read(path) do
      {:ok, text} ->
        lines = String.split(text, "\n", trim: true)
        rows = Enum.flat_map(lines, &parse(&1, now))
        if length(rows) != length(lines), do: rewrite(path, rows)
        rows

      {:error, _} ->
        []
    end
  end

  defp rewrite(path, rows) do
    AtomicFile.write!(path, Enum.map_join(rows, &(&1.line <> "\n")))
  rescue
    error -> Mix.shell().error("flake ledger not trimmed: #{Exception.message(error)}")
  end

  defp parse(line, now) do
    with [at, kind, module, name, file, blob, lane, seed, branch, head, passes] <-
           String.split(line, "\t"),
         {:ok, time, _} <- DateTime.from_iso8601(at),
         {n, ""} <- Integer.parse(passes),
         true <- DateTime.diff(now, time, :day) < @window_days do
      [
        %{
          line: line,
          kind: kind,
          module: module,
          name: name,
          file: file,
          blob: blob,
          lane: lane,
          seed: seed,
          branch: branch,
          head: head,
          passes: n
        }
      ]
    else
      _ -> []
    end
  end

  defp judge(rows, root, opts) do
    {burst, rest} = Enum.split_with(rows, &(&1.kind == "test" and &1.passes >= @burst))
    reported = bursts(burst)
    blob = Keyword.get(opts, :blob, &blob(root, &1))
    quarantined = Keyword.get_lazy(opts, :quarantined, fn -> quarantined(root) end)

    over =
      rest
      |> Enum.filter(&(&1.blob == blob.(&1.file)))
      |> Enum.reject(&(&1.kind == "test" and quarantined.(&1.file, &1.name)))
      |> Enum.group_by(&{&1.kind, &1.file, &1.module, &1.name})
      |> Enum.filter(fn {_key, rows} -> length(rows) >= @budget end)
      |> Enum.sort()

    gate = Keyword.get(opts, :gate, :precommit)

    off? =
      Keyword.get_lazy(opts, :off, fn ->
        Gatehouse.Config.env("GATEHOUSE_FLAKE_BUDGET") == "off"
      end)

    ctx = %{root: root, opts: opts, branch: branch(root, opts), changed: nil, closure: nil}

    {lines, _ctx} =
      Enum.map_reduce(over, ctx, fn {{kind, file, _m, _n}, rows} = entry, ctx ->
        {ctx, touched?} =
          if gate == :prepush and not off?, do: touched(ctx, kind, file, rows), else: {ctx, false}

        {{touched?, message(entry, rows)}, ctx}
      end)

    {for({true, line} <- lines, do: line), reported ++ for({false, line} <- lines, do: line)}
  end

  defp bursts(rows) do
    rows
    |> Enum.group_by(&{&1.lane, &1.seed, &1.head})
    |> Enum.sort()
    |> Enum.map(fn {{lane, seed, head}, rows} ->
      "  flake ledger: lane-wide burst in #{lane} (seed #{seed}, commit #{head}): " <>
        "#{hd(rows).passes} tests passed on retry together, charged to none"
    end)
  end

  defp touched(ctx, kind, file, rows) do
    ctx = ensure_changed(ctx)

    files =
      if kind == "test", do: closure(ctx, file), else: [file]

    {ctx,
     Enum.any?(files, &MapSet.member?(ctx.changed, &1)) or
       Enum.any?(rows, &(&1.branch == ctx.branch))}
  end

  defp ensure_changed(%{changed: nil, opts: opts, root: root} = ctx),
    do: %{ctx | changed: MapSet.new(Keyword.get_lazy(opts, :changed, fn -> changed(root) end))}

  defp ensure_changed(ctx), do: ctx

  defp closure(%{opts: opts, root: root}, file) do
    case opts[:closure] do
      nil -> [file | graph_closure(root, file)]
      fun -> [file | Enum.to_list(fun.(file))]
    end
  end

  defp graph_closure(root, file) do
    graph = Affected.graph(root, Store.default(root))
    graph |> Closure.closure_in(file) |> Enum.to_list()
  rescue
    _ -> []
  end

  defp message({{"test", file, module, name}, _}, rows) do
    "  #{file}: #{module} #{name} passed on retry in #{length(rows)} runs in the last " <>
      "#{@window_days} days on this file's current blob (#{listing(rows)}); " <>
      "fix the test, or quarantine it with an owner and a date"
  end

  defp message({{"unattributed", file, worker, _}, _}, rows) do
    "  #{file}: worker #{worker} left unattributed jobs in #{length(rows)} runs in the last " <>
      "#{@window_days} days on this file's current blob (#{listing(rows)}); " <>
      "carry the owner into its jobs with `Lagrange.Owner.carry/0`, or quarantine its tests with an owner and a date"
  end

  defp listing(rows),
    do: Enum.map_join(rows, ", ", &"#{&1.lane} seed #{&1.seed} on #{&1.branch}@#{&1.head}")

  defp blob(root, file) do
    case System.cmd("git", ["rev-parse", "HEAD:" <> file], cd: root, stderr_to_stdout: true) do
      {out, 0} -> String.trim(out)
      _ -> nil
    end
  end

  defp branch(root, opts) do
    Keyword.get_lazy(opts, :branch, fn ->
      case System.cmd("git", ["rev-parse", "--abbrev-ref", "HEAD"],
             cd: root,
             stderr_to_stdout: true
           ) do
        {out, 0} -> String.trim(out)
        _ -> nil
      end
    end)
  end

  defp changed(root) do
    with {base, 0} <-
           System.cmd("git", ["merge-base", Gatehouse.Base.ref(root), "HEAD"],
             cd: root,
             stderr_to_stdout: true
           ),
         {out, 0} <-
           System.cmd("git", ["diff", "--name-only", String.trim(base)],
             cd: root,
             stderr_to_stdout: true
           ) do
      String.split(out, "\n", trim: true)
    else
      _ -> []
    end
  end

  defp quarantined(root) do
    names =
      for suite <- Quarantine.suites(root),
          tag <- Quarantine.tags(Path.join(root, suite)),
          test <- tag.tests,
          into: MapSet.new(),
          do: {Path.join(suite, tag.file), "test " <> to_string(test.name)}

    fn file, name -> MapSet.member?(names, {file, name}) end
  end
end
