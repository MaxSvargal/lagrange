defmodule Mix.Tasks.Ops.DomainGraph do
  @shortdoc "Prints the domain reference graph and checks it against its baseline"

  @moduledoc """
  Print the domain reference graph and check it against its baseline. Run
  from the repository root:

      mix ops.domain_graph
      mix ops.domain_graph --edges
      mix ops.domain_graph --check
      mix ops.domain_graph --write-baseline [--allow-raise]

  `--check` is the `domain_graph` precommit step (`verification/FR-043`): it
  prints no matrix and exits non-zero when an edge is new, over its count, or
  one `Ops.DomainGraph.forbidden/3` names.
  `--write-baseline` lowers `ops/baselines/domain_graph.tsv`; with
  `--allow-raise` it writes the measured graph whole.
  """
  use Mix.Task

  @requirements ["app.config"]

  @impl Mix.Task
  def run(argv) do
    repo_root = File.cwd!()
    baseline_path = Path.join(repo_root, "ops/baselines/domain_graph.tsv")
    relative = Path.relative_to(baseline_path, repo_root)
    argv = argv

    counts = Ops.DomainGraph.measure(repo_root)

    baseline =
      case File.read(baseline_path) do
        {:ok, text} -> Gatehouse.Graph.Baseline.read(text)
        {:error, _} -> %{}
      end

    {over, under} = Ops.DomainGraph.check(baseline, counts)

    if "--check" not in argv do
      summary = Ops.DomainGraph.summary(counts)

      IO.puts(Ops.DomainGraph.matrix(counts))
      IO.puts("")
      IO.puts("#{summary.references} cross-domain references over #{summary.edges} edges")
      IO.puts("#{length(summary.mutual)} mutually-referencing pairs:")

      for {a, b} <- summary.mutual do
        IO.puts("  #{a} <-> #{b} (#{Map.fetch!(counts, {a, b})}/#{Map.fetch!(counts, {b, a})})")
      end

      if "--edges" in argv do
        IO.puts("")
        IO.puts("edges, one line each:")

        for {{from, to}, count} <- Enum.sort(counts) do
          IO.puts("  Lagrange.#{from} -> Lagrange.#{to}  #{count}")
        end
      end

      IO.puts("")
    end

    cond do
      "--write-baseline" in argv and "--allow-raise" in argv ->
        File.write!(baseline_path, Ops.DomainGraph.to_baseline(counts))

        IO.puts("wrote #{relative} as measured")

      "--write-baseline" in argv ->
        File.write!(
          baseline_path,
          Ops.DomainGraph.to_baseline(Gatehouse.Graph.Baseline.lowered(baseline, counts))
        )

        IO.puts("wrote #{relative}, lowered (#{length(under)} edges)")

        if over != [] do
          IO.puts("left out, as they would raise it (rerun with --allow-raise to write them):")
          Enum.each(over, &IO.puts/1)
        end

      true ->
        case Ops.DomainGraph.forbidden(counts) do
          [] -> :ok
          lines -> Mix.raise("edges no baseline admits:\n  " <> Enum.join(lines, "\n  "))
        end

        {:ok, report} = Ops.DomainGraph.verdict(baseline, counts)
        IO.puts(report)
    end
  end
end
