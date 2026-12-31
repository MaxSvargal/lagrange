defmodule Gatehouse.Handback.Quick do
  @moduledoc """
  The one check a lane runs at its end, `mix gatehouse.handback --quick` (`gates/FR-2003`): in the
  lane's own tree and over the files it changed since the base, `compile`, `format` and `credo`,
  then the static steps `handback: [quick: [STEP]]` names. It merges, fetches and records nothing.

  `run/2` starts one child, `static/1` in the gate's environment, reads its rows and output, and
  returns the exit status with the lines to print: 1 with one line per finding, 75 when nothing is
  red but a check could not run, 0 with what was checked and what the train still checks.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Base, Config, Environment, Gates, Landing, Planner, Result, StaticCheck}
  alias Gatehouse.{StepRun, Steps, Touched}
  alias Gatehouse.Handback.Checks

  @always ~w(compile format credo)
  @default ~w(source_rules text migrations.check lagrange.migrations.check)
  @static ["mix", "gatehouse.static", "--changed"]
  @affected ["mix", "gatehouse.affected", "--files"]
  @stops [:failed, :blocked, :environment]
  @no_verdict 75
  @said ~r/^\s*(?:warning|error): (.+)$/
  @place ~r{└─ (\S+:\d+).*}u
  @failed_test ~r/^\s+\d+\) (test .+) \([\w.]+\)\s*\n\s+(\S+\.exs):(\d+)/m
  @ansi ~r/\e\[[0-9;]*m/

  @doc """
  Checks the lane at `root`. `base:` the ref to diff against, `tests:` runs the test files the
  tasks the lane ticked name, `cmd:` an `(argv, dir, env -> {output, status})` that runs a child.
  """
  @spec run(Path.t(), keyword()) :: {0 | 1 | 75, [String.t()]}
  def run(root, opts \\ []) do
    Base.with_ref(opts[:base], fn ->
      base = Base.ref(root)

      case Touched.files(root) do
        :all -> {@no_verdict, ["not checked: every step: no diff against the base #{base}"]}
        touched -> check(root, base, touched, opts)
      end
    end)
  end

  defp check(root, base, touched, opts) do
    env = [{"GATEHOUSE_BASE", base} | gate_env()]
    run = opts[:cmd] || (&Checks.run/3)
    cmd = &run.(&1, root, env)
    found = @static |> cmd.() |> judge(root, touched)

    found =
      if opts[:tests],
        do: tests(found, named(root, base), root, cmd),
        else: %{found | left: ["tests" | found.left]}

    report(found, "#{MapSet.size(touched)} files changed since #{base}")
  end

  defp gate_env do
    case Gates.gate_env(Mix.Project.get(), Mix.env()) do
      nil -> []
      env -> [{"MIX_ENV", to_string(env)}]
    end
  end

  defp report(%{red: [_ | _]} = found, _scope), do: {1, found.red ++ unchecked(found)}
  defp report(%{unchecked: [_ | _]} = found, _scope), do: {@no_verdict, unchecked(found)}

  defp report(found, scope) do
    others = for line <- found.others, do: "red in a file this lane did not change: #{line}"
    left = "left to the train: #{Enum.join(found.left, ", ")}"
    {0, others ++ ["hand-back: quick ok, #{scope}: #{Enum.join(found.ok, ", ")}", left]}
  end

  defp unchecked(found),
    do: for({name, why} <- found.unchecked, do: "not checked: #{name}: #{why}")

  # The child's output: a JSON row per step, `[STEP] ` lines, and lines no step owns, which are
  # the compiler's or, of a step that ran alone, its own.
  defp judge({out, status}, root, touched) do
    lines =
      out |> String.replace(@ansi, "") |> String.replace(root <> "/", "") |> String.split("\n")

    rows = for line <- lines, {:ok, %{"quick" => _} = row} <- [JSON.decode(line)], do: row
    {last, rows} = Enum.split_with(rows, &(&1["quick"] == "left"))
    empty = %{red: [], unchecked: [], others: [], ok: [], left: []}
    found = Enum.reduce(rows, empty, &row(&1, &2, lines, root, touched))

    case last do
      [%{"steps" => left} | _] ->
        %{found | left: left}

      [] ->
        unchecked(found, "the steps after it", "the run ended with #{status}: #{first(lines)}")
    end
  end

  defp unchecked(found, name, why), do: Map.update!(found, :unchecked, &(&1 ++ [{name, why}]))

  defp row(%{"quick" => name, "status" => "failed"} = row, found, lines, root, touched) do
    message = String.split(row["message"], "\n")

    own =
      for "[" <> _ = line <- lines,
          [_, text] <- [String.split(line, "[#{name}] ", parts: 2)],
          do: text

    loose = Enum.reject(lines, &(&1 =~ ~r/\A(?:\[[\w.: ]+\] |\{"quick":)/))
    own = if name == "compile", do: own ++ loose, else: own ++ message

    located =
      case located(name, own, root, touched) do
        [] -> located(name, loose, root, touched)
        some -> some
      end

    {mine, others} = Enum.split_with(located, &(name == "compile" or &1.file in touched))
    say = fn findings -> Enum.map(findings, &line(name, &1)) end

    cond do
      mine != [] -> %{found | red: found.red ++ say.(mine)}
      others != [] -> %{found | others: found.others ++ say.(others)}
      true -> %{found | red: found.red ++ ["#{name}: #{first(own ++ message)}"]}
    end
  end

  defp row(%{"quick" => name, "status" => status}, found, _lines, _root, _touched)
       when status in ~w(ok unaffected warned earlier cached),
       do: %{found | ok: found.ok ++ [name]}

  defp row(%{"quick" => name} = row, found, _lines, _root, _touched),
    do: unchecked(found, name, row["message"])

  defp located(name, lines, root, touched) do
    findings =
      for finding <- Landing.findings(name, lines |> said() |> Enum.join("\n")),
          file = file(finding.file, root, touched),
          do: %{finding | file: file, message: reason(finding)}

    with_line = for finding <- findings, finding.line, do: finding.file

    findings
    |> Enum.reject(&(&1.line == nil and &1.file in with_line))
    |> Enum.uniq_by(&{&1.file, &1.line})
  end

  # The compiler says what is wrong some lines above the place.
  defp said(lines) do
    {lines, _said} =
      Enum.map_reduce(lines, nil, fn line, said ->
        cond do
          match = Regex.run(@said, line) -> {line, List.last(match)}
          said != nil and line =~ @place -> {Regex.replace(@place, line, "\\1: #{said}"), nil}
          true -> {line, said}
        end
      end)

    lines
  end

  # A package names its files from its own directory; a file under neither is no source of the lane.
  defp file(nil, _root, _touched), do: nil
  defp file("deps/" <> _, _root, _touched), do: nil
  defp file("_build/" <> _, _root, _touched), do: nil

  defp file(file, root, touched) do
    if File.regular?(Path.join(root, file)) do
      file
    else
      case Enum.filter(touched, &String.ends_with?(&1, "/" <> file)) do
        [one] -> one
        _ -> nil
      end
    end
  end

  defp reason(%{file: file, message: message}) do
    [_, rest] = String.split(message, file, parts: 2)
    String.replace(rest, ~r/\A[:\d]*\s*/, "")
  end

  defp line(name, finding) do
    where = Enum.join(for(part <- [finding.file, finding.line], part, do: part), ":")
    Enum.join([where, name | if(finding.message == "", do: [], else: [finding.message])], ": ")
  end

  defp first(lines) do
    lines = lines |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))
    Enum.find(lines, List.first(lines, "no output"), &(&1 =~ ~r/error|warning|undefined|fail/i))
  end

  defp named(root, base) do
    for extension <- Config.get(:extensions, [], root),
        Code.ensure_loaded?(extension) and function_exported?(extension, :task_tests, 2),
        file <- extension.task_tests(root, base),
        uniq: true,
        do: file
  end

  defp tests(found, [], _root, _cmd),
    do: unchecked(found, "tests", "no task this lane ticked names a test file")

  defp tests(found, files, root, cmd) do
    missing = Enum.reject(files, &File.regular?(Path.join(root, &1)))

    cond do
      missing != [] -> unchecked(found, "tests", "no single file is #{Enum.join(missing, ", ")}")
      "compile" not in found.ok -> unchecked(found, "tests", "compile did not pass")
      true -> (@affected ++ [Enum.join(files, ",")]) |> cmd.() |> judge_tests(found, files)
    end
  end

  defp judge_tests({out, status}, found, files) do
    out = String.replace(out, @ansi, "")
    ran = Regex.run(~r/^(\d+) of \d+ test files selected/m, out)

    cond do
      status == 0 and match?([_, _], ran) and String.to_integer(List.last(ran)) == length(files) ->
        %{found | ok: found.ok ++ ["#{length(files)} test files"]}

      status == 0 ->
        unchecked(found, "tests", "not every file is in a test lane: #{Enum.join(files, ", ")}")

      StaticCheck.lost?(status) ->
        unchecked(found, "tests", "the run ended with #{status}")

      true ->
        failed =
          for [_, name, file, line] <- Regex.scan(@failed_test, out), uniq: true do
            "#{Enum.find(files, file, &String.ends_with?(&1, file))}:#{line}: #{name}"
          end

        failed = if failed == [], do: ["tests: #{first(String.split(out, "\n"))}"], else: failed
        %{found | red: found.red ++ failed}
    end
  end

  @doc "Prints what `run/2` returns for the lane at `root` and exits with its status."
  @spec main(Path.t(), keyword()) :: :ok
  def main(root, opts) do
    {status, lines} = run(root, opts)
    for line <- lines, do: Mix.shell().info(line)
    if status == 0, do: :ok, else: exit({:shutdown, status})
  end

  @doc """
  Runs the steps in this VM on the changed files: `compile` beside `format`, then, once it
  compiled, every other step side by side. Prints a JSON row as each ends, and last the steps of
  the precommit gate it did not run.
  """
  @spec static(Path.t()) :: :ok
  def static(root) do
    config = Config.read(root)
    {first, rest, missing} = steps(root, config)

    opts = [
      changed: Gates.changed(),
      planner: planner(config),
      classify: &Environment.classify(&1, root: root),
      on_result: &say/1
    ]

    stopped = for result <- Gates.run(first, opts), result.status in @stops, do: result.step.name

    if "compile" in stopped,
      do:
        for(step <- rest, do: say(%Result{step: step, status: :blocked, blocked_by: ["compile"]})),
      else: Gates.run(rest, opts)

    for name <- missing, do: say(name, "missing", "no gate of .gatehouse.exs declares this step")
    ran = Enum.map(first ++ rest, & &1.name) ++ missing
    left = for step <- Gates.steps(:precommit, config), step.name not in ran, do: step.name
    left = if "credo" in ran, do: left, else: left ++ ["credo (not in this project)"]
    IO.puts(JSON.encode!(%{quick: "left", steps: left}))
  end

  defp say(%Result{status: :blocked} = result),
    do:
      say(
        result.step.name,
        "blocked",
        "needs #{Enum.join(result.blocked_by, ", ")}, which did not pass"
      )

  defp say(result), do: say(result.step.name, to_string(result.status), result.message || "")

  defp say(name, status, message),
    do: IO.puts(JSON.encode!(%{quick: name, status: status, message: message}))

  defp steps(root, config) do
    named = Config.section(:handback, root)[:quick]
    declared = Map.new(StepRun.steps(config), &{&1.name, &1})
    names = Enum.uniq(@always ++ (named || @default))
    steps = for name <- names, step = declared[name] || built_in(name), do: alone(step)
    {first, rest} = Enum.split_with(steps, &(&1.name in ~w(compile format)))
    {first, rest, (named || []) -- Enum.map(steps, & &1.name)}
  end

  defp built_in("credo"), do: if(Mix.Task.get("credo"), do: Steps.step(:credo))
  defp built_in(name) when name in @always, do: Steps.step(String.to_existing_atom(name))
  defp built_in(_name), do: nil

  # Every red shows in one run, so no step waits on another's verdict but the compile's.
  defp alone(%{name: name} = step) do
    step = %{step | tier: nil, after: [], needs: []}
    step = if name in ~w(format credo), do: %{step | scope: step.scope || name}, else: step

    # Its own format prints a finding over several lines.
    if name == "credo" and String.starts_with?(step.command || "", "credo"),
      do: %{step | args: step.args ++ ["--format", "flycheck"]},
      else: step
  end

  defp planner(config) do
    planner = Planner.function(config)
    if planner == (&Planner.Whole.plan/2), do: &Planner.Diff.plan/2, else: planner
  end
end
