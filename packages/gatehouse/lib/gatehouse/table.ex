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

  @tier_bound 45
  @tier_window 20

  @doc """
  The cheap tier of each gate in `lists`: each step with `tier: :cheap`, its
  tier and its median over its last #{@tier_window} ledger rows (`medians`,
  `Gatehouse.Catches.medians/2`), then a warning per cheap step whose median
  exceeds #{@tier_bound} s, so a step that grew is moved out of the tier
  (`testing/FR-1292`). Empty with no cheap step.
  """
  @spec tiers(%{atom() => [Step.t()]}, %{String.t() => number()}) :: String.t()
  def tiers(lists, medians) do
    rows =
      for {gate, steps} <- Enum.sort(lists), %Step{tier: :cheap} = step <- steps do
        {gate, step.name, medians[step.name]}
      end

    if rows == [] do
      ""
    else
      warnings =
        for {name, median} <- rows |> Enum.map(&Tuple.delete_at(&1, 0)) |> Enum.uniq(),
            is_number(median) and median > @tier_bound,
            do:
              "warning: cheap step `#{name}` has a median of #{seconds(median)} over its last " <>
                "#{@tier_window} ledger rows, over the #{@tier_bound} s bound; move it out of the cheap tier\n"

      "Cheap tier:\n\n| Gate | Step | Tier | Median |\n|---|---|---|---|\n" <>
        Enum.map_join(rows, "\n", fn {gate, name, median} ->
          "| #{gate} | `#{name}` | cheap | #{if median, do: seconds(median), else: "not measured"} |"
        end) <> "\n" <> if(warnings == [], do: "", else: "\n" <> Enum.join(warnings))
    end
  end

  defp seconds(value), do: :erlang.float_to_binary(value / 1, decimals: 1) <> " s"

  defp fix_cell(:precommit, {:run, _} = fix), do: Gates.fix_text(fix) <> "; `mix fix` runs it"
  defp fix_cell(_gate, fix), do: Gates.fix_text(fix)

  defp needs_text(%{suites: false, needs: needs}) when length(needs) > 3, do: "all above"
  defp needs_text(%{needs: needs}), do: Enum.map_join(needs, ", ", &"`#{&1}`")

  defp cell(text), do: String.replace(text, "|", "\\|")

  # `:ok`, or `{:error, problems}` naming each step with no fix, each
  # static step of a push gate that needs another (`testing/FR-939`) and
  # each step judged per actor with no `actor: true` (`testing/FR-1343`).
  @doc false
  @spec check(%{atom() => [Step.t()]}, keyword()) :: :ok | {:error, [String.t()]}
  def check(lists, opts \\ []) do
    fixless =
      for {gate, steps} <- lists,
          step <- steps,
          blank_fix?(step.fix),
          do: "#{gate} step `#{step.name}` declares no fix"

    case fixless ++
           edges(lists) ++
           actorless(lists) ++ undeclared(lists, opts[:step_inputs]) ++ unbounded(lists) do
      [] -> :ok
      problems -> {:error, problems}
    end
  end

  # gates/FR-085: a step of the openspec_check list declares `paths:` or says
  # in `whole:` why it reads the whole tree.
  defp unbounded(lists) do
    for step <- Map.get(lists, :openspec_check, []),
        not (match?([_ | _], step.paths) or
               (is_binary(step.whole) and String.trim(step.whole) != "")),
        do:
          "openspec_check step `#{step.name}` declares neither `paths:` nor `whole:`; declare the globs it reads, or write in `whole:` why it reads the whole tree"
  end

  # gates/FR-032: in the commit and push gates, with a baseline (`%{step => row}`), a step other than
  # `compile` and a suite declares one of `paths:`, `reads:` and `tree:` or
  # has a row; a row names a step that exists and does not declare one; a
  # `tree:` reason is not blank and stands alone. No baseline, no rule.
  defp undeclared(_lists, nil), do: []

  defp undeclared(lists, baseline) do
    steps =
      lists
      |> Map.take([:precommit, :prepush])
      |> Map.values()
      |> List.flatten()
      |> Enum.uniq_by(& &1.name)

    declared? = &(is_list(&1.paths) or is_list(&1.reads) or is_binary(&1.tree))

    missing =
      for step <- steps,
          step.name != @compile_step and not step.suites and not declared?.(step),
          not Map.has_key?(baseline, step.name),
          do:
            "step `#{step.name}` declares none of `paths:`, `reads:` and `tree:`; declare its inputs, or add the row `#{step.name}<TAB>owner<TAB>end date<TAB>reason` to the step_inputs baseline"

    stale =
      for {name, _row} <- Enum.sort(baseline),
          step <- [Enum.find(steps, &(&1.name == name))],
          is_nil(step) or declared?.(step),
          do:
            "step_inputs baseline row `#{name}` is stale: " <>
              if(is_nil(step), do: "no such step", else: "the step declares its inputs") <>
              "; remove the row"

    blank =
      for step <- steps,
          is_binary(step.tree) and String.trim(step.tree) == "",
          do: "step `#{step.name}` declares `tree:` with no reason"

    both =
      for step <- steps,
          is_binary(step.tree) and (is_list(step.paths) or is_list(step.reads)),
          do: "step `#{step.name}` declares `tree:` beside `paths:` or `reads:`; keep one"

    missing ++ stale ++ blank ++ both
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

  # `step_inputs: [baseline: path]` in the config: `%{step => [owner, end, reason]}`,
  # or nil with no section. A missing file, and a row with no owner, end date
  # or reason, stop the check.
  @doc false
  @spec step_inputs(keyword()) :: %{String.t() => [String.t()]} | nil
  def step_inputs(config) do
    case get_in(config, [:step_inputs, :baseline]) do
      nil ->
        nil

      path ->
        case File.read(Path.join(Config.root(), path)) do
          {:ok, text} -> rows(text)
          {:error, _} -> Mix.raise("gates.check: step_inputs baseline `#{path}` is missing")
        end
    end
  end

  @doc false
  @spec rows(String.t()) :: %{String.t() => [String.t()]}
  def rows(text) do
    for line <- String.split(text, "\n", trim: true),
        not String.starts_with?(line, "#"),
        [name | rest] = String.split(line, "\t"),
        into: %{} do
      if length(rest) < 3 or Enum.any?(Enum.take(rest, 3), &(String.trim(&1) == "")),
        do:
          Mix.raise(
            "gates.check: baseline row `#{name}` needs an owner, an end date and a reason"
          ),
        else: {name, rest}
    end
  end

  @doc """
  The gate table of the configured gates, then each step a `skip:` drops with
  its reason, the cheap tier, and each step's `warns:`.
  """
  @spec text(keyword()) :: String.t()
  def text(config \\ Config.read()) do
    sections = config |> Gates.module() |> sections() |> with_openspec(config)
    lists = lists(sections, config)

    table(lists, sections) <>
      skipped(Gates.skips(config[:gates])) <>
      tiers(lists, Gatehouse.Catches.medians(Config.root())) <>
      warns(lists)
  end

  @doc """
  Each step of `lists` that declares `warns:`, with its gate, change and date
  (`verification/FR-1176`). Empty with none.
  """
  @spec warns(%{atom() => [Step.t()]}) :: String.t()
  def warns(lists) do
    rows =
      for {gate, steps} <- Enum.sort(lists), %Step{warns: [_ | _] = warns} = step <- steps do
        "| #{gate} | `#{step.name}` | `#{warns[:change]}` | #{warns[:until]} |"
      end

    if rows == [],
      do: "",
      else:
        "\nWarnings, each with its owner and end:\n\n| Gate | Step | Change | Until |\n|---|---|---|---|\n" <>
          Enum.join(rows, "\n") <> "\n"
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

  defp generated(config, root) do
    Path.join([root, "_build", "docs", Path.basename(Keyword.get(config, :table, "gates.md"))])
  end

  @doc """
  `mix gatehouse.table [--write]` over the configured gates: writes the
  table to the build directory and fails on a step with no fix. It prints
  the cheap tier and its warnings (`tiers/2`). `--write`
  is accepted and changes nothing more.
  """
  def main(_argv, config \\ Config.read()) do
    Mix.Task.run("compile")
    module = Gates.module(config)
    sections = sections(module)
    lists = lists(sections, config)
    path = generated(config, Config.root())
    File.mkdir_p!(Path.dirname(path))
    tiers = tiers(lists, Gatehouse.Catches.medians(Config.root()))
    File.write!(path, table(lists, sections) <> tiers)
    if tiers != "", do: Mix.shell().info(tiers)

    case check(lists, step_inputs: step_inputs(config)) do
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
