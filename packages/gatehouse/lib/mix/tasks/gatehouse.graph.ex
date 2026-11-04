defmodule Mix.Tasks.Gatehouse.Graph do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Checks the edges of the graph: sources against layers, contexts and baseline"
  @moduledoc """
  Prints each finding of `Gatehouse.Graph.violations/2` over the edges of
  the `graph:` in `.gatehouse.exs`.

      mix gatehouse.graph                                  # prints the findings
      mix gatehouse.graph --check                          # also fails on a finding
      mix gatehouse.graph --write-baseline [--allow-raise] # rewrites the baseline
      mix gatehouse.graph --seed-ranks                     # prints proposed ranks

  `--check` reports a `baseline` or `ceiling` finding without failing on it.
  `--write-baseline` lowers each edge of `graph: [baseline:]` to its measured
  count and drops vanished ones; with `--allow-raise` it writes the measure.
  `--seed-ranks` prints a `rank:` for each unranked context and each edge
  that breaks the proposed order (`verification/FR-997`); it writes no file.
  """
  use Mix.Task

  alias Gatehouse.Graph.Baseline

  @reported ["baseline", "ceiling"]

  @impl Mix.Task
  def run(args) do
    Mix.Task.run("compile")
    root = Gatehouse.Config.root()
    config = Gatehouse.Graph.config(root)
    edges = Gatehouse.Graph.edges(root, config)

    cond do
      "--write-baseline" in args ->
        write_baseline(root, config, edges, "--allow-raise" in args)

      "--seed-ranks" in args ->
        for line <- Gatehouse.Graph.Ranks.report(edges, config), do: Mix.shell().info(line)

      true ->
        check(edges, config, "--check" in args)
    end
  end

  defp check(edges, config, check?) do
    findings = Gatehouse.Graph.violations(edges, config)
    Enum.each(findings, &Mix.shell().info(Gatehouse.Finding.describe(&1)))
    failing = Enum.reject(findings, &(&1.rule in @reported))

    if check? and failing != [], do: Mix.raise("#{length(failing)} graph finding(s)")
    Gatehouse.Gates.reported(Enum.map(findings -- failing, &Gatehouse.Finding.describe/1))
  end

  defp write_baseline(root, config, edges, raise?) do
    path = Path.join(root, Gatehouse.Config.section(:graph, root)[:baseline])
    contexts = Map.new(config[:contexts])

    measured =
      for {from, to, n} <- edges, is_map_key(contexts, to), reduce: %{} do
        acc -> Map.update(acc, {from, to}, n, &(&1 + n))
      end

    text = File.read!(path)
    header = text |> String.split("\n") |> Enum.take_while(&String.starts_with?(&1, "#"))
    counts = if raise?, do: measured, else: Baseline.lowered(Baseline.read(text), measured)

    File.write!(path, Baseline.write(Enum.join(header, "\n") <> "\n", counts))
    Mix.shell().info("gatehouse.graph: wrote #{Path.relative_to(path, root)}")
  end
end
