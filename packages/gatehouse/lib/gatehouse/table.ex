defmodule Gatehouse.Table do
  @moduledoc """
  The gate table a doc holds between `<!-- gates:start -->` and
  `<!-- gates:end -->`: each gate's steps with what they check, their scope,
  needs, what they guard and fix. `mix gatehouse.table` writes or checks it.
  """

  alias Gatehouse.{Config, Gates, Step}

  @start "<!-- gates:start -->"
  @stop "<!-- gates:end -->"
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

  @doc "The gate table the docs hold between the markers."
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

        needs = if step.needs == [], do: "", else: needs_text(step.needs)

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

  defp needs_text(needs) when length(needs) > 3, do: "all above"
  defp needs_text(needs), do: Enum.map_join(needs, ", ", &"`#{&1}`")

  defp cell(text), do: String.replace(text, "|", "\\|")

  @doc """
  `:ok`, or `{:error, problems}` naming each step with no fix, each
  static step of a push gate that needs another (`testing/FR-939`), and
  each step the docs' table lacks or has in excess.
  """
  @spec check(%{atom() => [Step.t()]}, String.t(), [Gatehouse.Gate.table()], String.t()) ::
          :ok | {:error, [String.t()]}
  def check(lists, doc, sections \\ @sections, doc_path \\ "the doc") do
    fixless =
      for {gate, steps} <- lists,
          step <- steps,
          blank_fix?(step.fix),
          do: "#{gate} step `#{step.name}` declares no fix"

    region =
      case region(doc) do
        {:ok, region} -> region
        :error -> nil
      end

    drift =
      cond do
        region == nil ->
          ["#{doc_path} has no #{@start} ... #{@stop} region"]

        region == table(lists, sections) ->
          []

        true ->
          names = for {_, steps} <- lists, step <- steps, uniq: true, do: step.name

          missing =
            Enum.reject(
              names,
              &(String.contains?(region, "| `#{&1}` |") or String.contains?(region, "| #{&1} |"))
            )

          [
            "#{doc_path}'s gate table differs from the aliases" <>
              if(missing == [], do: "", else: "; it lacks: #{Enum.join(missing, ", ")}")
          ]
      end

    case fixless ++ edges(lists) ++ drift do
      [] -> :ok
      problems -> {:error, problems}
    end
  end

  # In a push gate a static step needs only compile, so one run reports every
  # static failure, and a test stage needs every static step before it
  # (`testing/FR-939`). A step that needs some static steps but not all is
  # a static step with an edge.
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

  defp region(doc) do
    with [_, rest] <- String.split(doc, @start <> "\n", parts: 2),
         [region, _] <- String.split(rest, @stop, parts: 2) do
      {:ok, region}
    else
      _ -> :error
    end
  end

  @doc "`doc` with its region replaced by the current table."
  def write_region(doc, lists, sections \\ @sections) do
    [head, rest] = String.split(doc, @start <> "\n", parts: 2)
    [_, tail] = String.split(rest, @stop, parts: 2)
    head <> @start <> "\n" <> table(lists, sections) <> @stop <> tail
  end

  @doc """
  `mix gatehouse.table [--write|--check]` over the configured gates and the
  doc named under `table:`.
  """
  def main(argv, config \\ Config.read()) do
    Mix.Task.run("compile")

    doc_path =
      Keyword.get(config, :table) || Mix.raise("gatehouse.table: no `table:` in .gatehouse.exs")

    path = Path.join(Config.root(), doc_path)
    module = Gates.module(config)
    sections = sections(module)
    lists = lists(sections, config)

    if "--write" in argv do
      File.write!(path, write_region(File.read!(path), lists, sections))
      Mix.shell().info("gates.check: wrote the gate table in #{doc_path}")
    end

    case check(lists, File.read!(path), sections, doc_path) do
      :ok ->
        Mix.shell().info("gates.check: every step has a fix and #{doc_path} lists them all")

      {:error, problems} ->
        Mix.raise("""
        gates.check:
        #{Enum.map_join(problems, "\n", &"  #{&1}")}
        Fix: run `mix gates.check --write`; give a step with no fix a `fix:`, and drop an edge between static steps, in #{inspect(module || :"gates: in .gatehouse.exs")}
        """)
    end
  end
end
