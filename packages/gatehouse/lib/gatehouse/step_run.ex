defmodule Gatehouse.StepRun do
  @moduledoc """
  One gate step run alone by name, or a shipped guard step (`readonly`,
  `test_integrity`, `task_ledger`) that no gate lists: it exits 0 when it
  passes or only reports and 1 when it blocks, and `--format json` prints each
  finding with its file, line, message, fix and whether it blocks. A step that
  is no `Gatehouse.Check` has one finding when it fails, its failure message.
  """

  alias Gatehouse.{Check, Config, Finding, Gates, Step}

  @guards ~w(readonly test_integrity)
  # The step of a package this one does not depend on.
  @ledger Gatehouse.OpenSpec.TaskLedger

  @type row :: %{
          rule: String.t(),
          file: String.t() | nil,
          line: pos_integer() | nil,
          message: String.t(),
          fix: String.t(),
          blocks: boolean()
        }

  @doc """
  Runs the step `argv` names (`<name> [--format text|json] [--all] [--files F1,F2]`) and
  returns the exit status. A step that reads a check's findings reads the whole tree, so
  `--all` only says so. `--files` runs a suites step over exactly those test files and is
  refused for any other step (`testing/FR-1422`). `NAME,NAME...` runs each named step in
  this VM, reports each, and returns 1 when any blocks (`testing/FR-2170`); it takes no
  step arguments and no `--files`.
  """
  @spec main([String.t()], Path.t()) :: 0 | 1
  def main(argv, root \\ Config.root()) do
    {name, format, args, files} = parse(argv)
    names = String.split(name, ",", trim: true)
    if names != [name] and (args != [] or files), do: usage()
    steps = if names -- @guards == [], do: [], else: steps(Config.read(root))

    {statuses, _} =
      Enum.map_reduce(names, %{}, &run_named(&1, steps, root, format, args, files, &2))

    Enum.max(statuses)
  end

  defp run_named(name, steps, root, format, args, files, seen) do
    step = fetch!(steps, name, root)
    step = if args == [], do: step, else: %{step | args: args}
    step = with_files(step, files)

    {rows, seen} =
      if format == "json",
        do: to_stderr(fn -> rows(step, steps, root, seen) end),
        else: rows(step, steps, root, seen)

    print(format, step, rows)
    blocked = Enum.any?(rows, & &1.blocks)
    {if(blocked, do: 1, else: 0), Map.put(seen, name, blocked)}
  end

  # `NAME ARGS...`: what follows the name besides `--format` and `--all` is the
  # step's own arguments, which replace those its gate list gives it.
  defp parse(argv) do
    case argv do
      [name | rest] when binary_part(name, 0, 1) != "-" ->
        {opts, args} = own(rest, [], [])
        format = Keyword.get(opts, :format, "text")

        if format in ["text", "json"],
          do: {name, format, args, opts[:files]},
          else: usage()

      _other ->
        case OptionParser.parse!(argv, strict: [format: :string, all: :boolean, files: :string]) do
          {opts, [name]} -> {name, Keyword.get(opts, :format, "text"), [], opts[:files]}
          _other -> usage()
        end
    end
  end

  defp own([], opts, args), do: {Enum.reverse(opts), Enum.reverse(args)}
  defp own(["--all" | rest], opts, args), do: own(rest, [{:all, true} | opts], args)
  defp own(["--format", value | rest], opts, args), do: own(rest, [{:format, value} | opts], args)
  defp own(["--files", value | rest], opts, args), do: own(rest, [{:files, value} | opts], args)
  defp own([arg | rest], opts, args), do: own(rest, opts, [arg | args])

  defp usage,
    do:
      Mix.raise(
        "usage: mix gatehouse.step NAME [ARGS...] [--format text|json] [--all] [--files F1,F2] | NAME,NAME... [--format text|json]"
      )

  defp with_files(step, nil), do: step
  defp with_files(%Step{suites: true} = step, files), do: %{step | args: ["--files", files]}

  defp with_files(%Step{command: "gatehouse.affected" <> _} = step, files),
    do: %{step | args: ["--files", files]}

  defp with_files(step, _files),
    do:
      Mix.raise(
        "gatehouse.step: --files runs a suites step over its files; #{step.name} is not a suites step"
      )

  @doc "The names of every step the gates of `root` define."
  @spec names(Path.t()) :: [String.t()]
  def names(root \\ Config.root()),
    do: root |> Config.read() |> steps() |> Enum.map(& &1.name)

  @doc false
  @spec steps(keyword()) :: [Step.t()]
  def steps(config) do
    config
    |> gates()
    |> Enum.flat_map(&Gates.steps(&1, config))
    |> Enum.uniq_by(& &1.name)
  end

  defp gates(config) do
    module = Gates.module(config)

    cond do
      module && function_exported?(module, :tables, 0) ->
        Enum.map(module.tables(), &elem(&1, 0))

      is_list(config[:gates]) ->
        Enum.uniq([:precommit, :prepush, :openspec_check | Keyword.keys(config[:gates])]) --
          [:preset, :skip, :loop_state_commits]

      true ->
        [:precommit, :prepush]
    end
  end

  defp fetch!(steps, name, root) do
    Enum.find(steps, &(&1.name == name)) || guard(name, root) ||
      Mix.raise(
        "gatehouse.step: no step #{inspect(name)}; the steps are " <>
          Enum.map_join(steps, ", ", & &1.name)
      )
  end

  # The guards the plugin's commit hook runs before an agent's commit
  # (`testing/FR-1033`) run as shipped when no gate lists them.
  defp guard("readonly", root),
    do: %{Gatehouse.Steps.step(:readonly) | run: fn _ -> Gatehouse.Readonly.run(root) end}

  defp guard("test_integrity", root) do
    %{
      Gatehouse.Steps.step(:test_integrity)
      | run: fn _ -> Gatehouse.SourceRules.TestIntegrity.run(root) end
    }
  end

  defp guard("task_ledger", _root),
    do: if(Code.ensure_loaded?(@ledger), do: apply(@ledger, :step, []))

  defp guard(_name, _root), do: nil

  defp rows(step, steps, root, seen) do
    needs = prerequisites(steps, step)
    known_failures = Enum.filter(needs, &Map.get(seen, &1.name, false))

    if known_failures == [] do
      pending = Enum.reject(needs, &Map.has_key?(seen, &1.name))
      results = if pending == [], do: [], else: Gates.run(pending)
      seen = Enum.reduce(results, seen, &Map.put(&2, &1.step.name, blocked?(&1)))
      failed = for result <- results, blocked?(result), do: result.step
      rows = if failed == [], do: run(step, root), else: [skipped(step, failed)]
      {rows, seen}
    else
      {[skipped(step, known_failures)], seen}
    end
  end

  defp blocked?(result), do: result.status in [:failed, :blocked, :environment]

  defp prerequisites(steps, step) do
    names = needed(steps, step.needs, [])
    Enum.filter(steps, &(&1.name in names))
  end

  defp needed(_steps, [], seen), do: seen

  defp needed(steps, [name | rest], seen) do
    if name in seen do
      needed(steps, rest, seen)
    else
      needs = steps |> Enum.find(%{needs: []}, &(&1.name == name)) |> Map.fetch!(:needs)
      needed(steps, needs ++ rest, [name | seen])
    end
  end

  defp skipped(step, failed) do
    names = Enum.map_join(failed, ", ", & &1.name)
    failure(step, "skipped: #{names} failed, and this step needs it")
  end

  defp run(%Step{check: nil} = step, _root) do
    case Gates.run([step]) do
      [result] ->
        if blocked?(result),
          do: [failure(step, result.message || "step did not finish")],
          else: []
    end
  end

  defp run(%Step{check: check} = step, root) do
    parent = self()
    tag = make_ref()

    probe = fn _argv ->
      Mix.Task.run("compile")
      send(parent, {tag, check.findings(root)})
    end

    [result] = Gates.run([%{step | run: probe}])

    receive do
      {^tag, findings} -> Enum.map(findings, &row(&1, step, check))
    after
      0 -> [failure(step, result.message || "the check returned no findings")]
    end
  end

  defp row(%Finding{} = finding, step, check) do
    %{
      rule: finding.rule || step.name,
      file: finding.file,
      line: finding.line,
      message: finding.message,
      fix: Gates.fix_text(step.fix),
      blocks: Finding.blocks?(finding, Check.blocking?(check))
    }
  end

  defp failure(step, message) do
    %{
      rule: step.name,
      file: nil,
      line: nil,
      message: message,
      fix: Gates.fix_text(step.fix),
      blocks: true
    }
  end

  defp to_stderr(fun) do
    {:ok, io} = StringIO.open("")
    leader = Process.group_leader()
    Process.group_leader(self(), io)

    try do
      fun.()
    after
      Process.group_leader(self(), leader)
      {_input, output} = StringIO.contents(io)
      StringIO.close(io)
      if output != "", do: IO.write(:stderr, output)
    end
  end

  defp print("json", step, rows),
    do: IO.puts(JSON.encode!(%{step: step.name, status: status(rows), findings: rows}))

  defp print("text", step, rows) do
    lines =
      if step.check,
        do: Enum.map(rows, &("  " <> Finding.describe(&1))),
        else: Enum.filter(Enum.map(rows, & &1.message), &String.starts_with?(&1, "skipped:"))

    fixes = rows |> Enum.map(&"  fix: #{&1.fix}") |> Enum.uniq()

    Mix.shell().info(Enum.join(["#{step.name}: #{status(rows)}" | lines ++ fixes], "\n"))
  end

  defp status([]), do: "passed"

  defp status(rows) do
    if Enum.any?(rows, & &1.blocks), do: "blocked", else: "reported"
  end
end
