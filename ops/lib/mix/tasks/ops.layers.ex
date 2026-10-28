defmodule Mix.Tasks.Ops.Layers do
  @shortdoc "Prints lines per layer, or the references that cross layers the wrong way"

  @moduledoc """
  Lines per layer and the references that cross layers the wrong way
  (`platform/FR-024`, `platform/FR-025`). From the repository root:

      mix ops.layers measure [--root DIR]
      mix ops.layers check [--root DIR]

  `check` lists each violation and the count, and exits 1 when the count
  exceeds `ceiling` in `ops/layers.exs`; with no ceiling, `mode: :blocking`
  allows none.
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    if main(argv) != 0, do: exit({:shutdown, 1})
  end

  @doc "Runs the command in `argv`, printing its report; returns the exit status."
  @spec main([String.t()]) :: 0 | 1
  def main(argv) do
    {opts, [command], _} = OptionParser.parse(argv, strict: [root: :string])
    root = Path.expand(opts[:root] || File.cwd!())
    declaration = Ops.Layers.declaration(root)

    case command do
      "measure" ->
        for {layer, lines} <- Ops.Layers.measure(root, declaration),
            do: IO.puts("#{layer} #{lines}")

        0

      "check" ->
        check(root, declaration)
    end
  end

  defp check(root, declaration) do
    violations = Ops.Layers.violations(root, declaration, contexts(root))
    ceiling = declaration[:ceiling] || if(declaration[:mode] == :blocking, do: 0)
    facades = Ops.Layers.facades(root)

    for {kind, file, module} = violation <- violations do
      fix = Ops.Layers.fix(violation, facades)
      IO.puts("#{kind} #{file} #{inspect(module)}" <> if(fix, do: ": #{fix}", else: ""))
    end

    IO.puts("layer violations: #{length(violations)}")

    cond do
      ceiling && length(violations) > ceiling ->
        IO.puts("layer violations exceed the ceiling of #{ceiling}")
        1

      ceiling && length(violations) < ceiling ->
        IO.puts(
          "layer violations are under the ceiling of #{ceiling}: lower it in ops/layers.exs"
        )

        0

      true ->
        0
    end
  end

  defp contexts(root), do: root |> Path.join("ops/contexts.exs") |> Code.eval_file() |> elem(0)
end
