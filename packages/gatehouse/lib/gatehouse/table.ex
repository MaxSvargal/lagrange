defmodule Gatehouse.Table do
  @moduledoc """
  The gate table: each gate's steps with what they check, their scope,
  needs, what they guard and fix. `mix gatehouse.table` writes it to the
  build directory and fails on a step with no fix; `mix gatehouse.brief
  --gates` prints it. No doc commits it (`testing/FR-1039`), so two lanes
  adding steps never conflict over it.
  """

  alias Gatehouse.{Config, Gates, Step}

  @compile_step "compile"
  @sections [{:precommit, :steps, "`mix precommit`"}, {:prepush, :steps, "`mix prepush`"}]

  @doc "The sections of the configured gate module, else precommit's and prepush's steps."
  @spec sections(module() | nil) :: [Gatehouse.Gate.table()]
  def sections(module) do
    if module && function_exported?(module, :tables, 0), do: module.tables(), else: @sections
  end

  @doc "Each section's gate with its steps."
  def lists(sections, config \\ Config.read()) do
    Map.new(sections, fn {gate, _kind, _title} -> {gate, Gates.steps(gate, config)} end)
  end

  @doc "The gate table of `lists`, one section per gate."
  @spec table(%{atom() => [Step.t()]}, [Gatehouse.Gate.table()]) :: String.t()
  def table(lists, sections \\ @sections) do
    sections
    |> Enum.map_reduce(%{}, fn
      {gate, :steps, title}, seen ->
        {kept, shared} = Enum.split_with(lists[gate], &(seen[&1.name] != step_key(&1)))
        seen = Enum.reduce(lists[gate], seen, &Map.put_new(&2, &1.name, step_key(&1)))
        {steps_table(gate, title, kept, shared != []), seen}

      section, seen ->
        {checks_table(lists, section), seen}
    end)
    |> elem(0)
    |> Enum.join("\n")
  end

  defp step_key(step), do: {step.checks, step.needs, step.guards, step.fix}

  defp steps_table(gate, title, steps, elided?) do
    rows =
      Enum.map_join(steps, "\n", fn step ->
        scoped =
          if gate == :precommit and Gatehouse.Planner.scoped?(step), do: "diff", else: "whole"

        needs = if step.needs == [], do: "", else: needs_text(step)

        "| `#{step.name}` | #{step.checks} | #{scoped} | #{needs} | #{step.guards} | #{cell(fix_cell(gate, step.fix))} |"
      end)

    note = if elided?, do: "A step not listed is in an earlier table, run whole.\n\n", else: ""

    "#{title}:\n\n#{note}| Step | Checks | Scope | Needs | Guards | Fix |\n|---|---|---|---|---|---|\n#{rows}\n"
  end

  defp checks_table(lists, {gate, :checks, title}) do
    "#{title}:\n\n| Check | Fix |\n|---|---|\n" <>
      Enum.map_join(lists[gate], "\n", fn step ->
        "| #{step.name} | #{cell(Gates.fix_text(step.fix))} |"
      end) <> "\n"
  end

  defp fix_cell(:precommit, {:run, _} = fix), do: Gates.fix_text(fix) <> "; `mix fix` runs it"
  defp fix_cell(_gate, fix), do: Gates.fix_text(fix)

  defp needs_text(%{suites: false, needs: needs}) when length(needs) > 3, do: "all above"
  defp needs_text(%{needs: needs}), do: Enum.map_join(needs, ", ", &"`#{&1}`")

  defp cell(text), do: String.replace(text, "|", "\\|")

  # `:ok`, or `{:error, problems}` naming each step with no fix, each
  # static step of a push gate that needs another (`testing/FR-939`) and
  # each step judged per actor with no `actor: true` (`testing/FR-1343`).
  @doc false
  @spec check(%{atom() => [Step.t()]}) :: :ok | {:error, [String.t()]}
  def check(lists) do
    fixless =
      for {gate, steps} <- lists,
          step <- steps,
          blank_fix?(step.fix),
          do: "#{gate} step `#{step.name}` declares no fix"

    case fixless ++ edges(lists) ++ actorless(lists) do
      [] -> :ok
      problems -> {:error, problems}
    end
  end

  # testing/FR-1343: a step whose check or run calls `Gatehouse.Actor` is
  # judged per actor, so its input key must hold the actor.
  defp actorless(lists) do
    for {gate, steps} <- lists,
        step <- steps,
        !step.actor,
        module = Gatehouse.Actor.read_by(step),
        do:
          "#{gate} step `#{step.name}` calls `Gatehouse.Actor` in #{inspect(module)} and declares no `actor: true`"
  end

  # In a push gate a static step needs only compile, so one run reports every
  # static failure, and a test stage needs every static step before it
  # (`testing/FR-939`). A step that needs some static steps but not all is
  # a static step with an edge. A step that runs the suites (`suites: true`) may
  # need the steps whose output it reads, which the gate table shows
  # (`testing/FR-1115`).
  defp edges(lists) do
    for {gate, steps} <- lists,
        gate != :precommit,
        {step, earlier} <- static_steps(steps),
        need <- step.needs,
        need != @compile_step and need in earlier,
        do:
          "#{gate} step `#{step.name}` needs `#{need}`; both are static steps, and a static step needs only `#{@compile_step}`"
  end

  defp static_steps(steps) do
    steps
    |> Enum.reduce({[], []}, fn step, {found, static} ->
      cond do
        step.suites -> {found, static}
        Enum.all?(step.needs, &(&1 == @compile_step)) -> {found, [step.name | static]}
        Enum.all?(static, &(&1 == @compile_step or &1 in step.needs)) -> {found, static}
        true -> {[{step, static} | found], [step.name | static]}
      end
    end)
    |> elem(0)
  end

  defp blank_fix?(nil), do: true
  defp blank_fix?({_, text}), do: String.trim(text) == ""
  defp blank_fix?(_), do: true

  @doc "The gate table of the configured gates, then each step a `skip:` drops with its reason."
  @spec text(keyword()) :: String.t()
  def text(config \\ Config.read()) do
    sections = config |> Gates.module() |> sections() |> with_openspec(config)
    table(lists(sections, config), sections) <> skipped(Gates.skips(config[:gates]))
  end

  defp with_openspec(sections, config) do
    if Gates.module(config) == nil and Gates.steps(:openspec_check, config) != [],
      do: sections ++ [{:openspec_check, :checks, "`mix gatehouse.run openspec_check`"}],
      else: sections
  end

  defp skipped(skips) when map_size(skips) == 0, do: ""

  defp skipped(skips) do
    "\nSkipped by `skip:`:\n\n| Step | Reason |\n|---|---|\n" <>
      Enum.map_join(Enum.sort(skips), "\n", fn {name, reason} ->
        "| `#{name}` | #{cell(reason)} |"
      end) <> "\n"
  end

  # Where `mix gatehouse.table` writes the table: the build directory.
  defp generated(config, root) do
    Path.join([root, "_build", "docs", Path.basename(Keyword.get(config, :table, "gates.md"))])
  end

  @doc """
  `mix gatehouse.table [--write]` over the configured gates: writes the
  table to the build directory and fails on a step with no fix. `--write`
  is accepted and changes nothing more.
  """
  def main(_argv, config \\ Config.read()) do
    Mix.Task.run("compile")
    module = Gates.module(config)
    sections = sections(module)
    lists = lists(sections, config)
    path = generated(config, Config.root())
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, table(lists, sections))

    case check(lists) do
      :ok ->
        Mix.shell().info(
          "gates.check: every step has a fix; `mix gatehouse.brief --gates` prints the table"
        )

      {:error, problems} ->
        Mix.raise("""
        gates.check:
        #{Enum.map_join(problems, "\n", &"  #{&1}")}
        Fix: give a step with no fix a `fix:`, drop an edge between static steps, and declare `actor: true` on a step that reads the actor, in #{inspect(module || :"gates: in .gatehouse.exs")}
        """)
    end
  end
end
