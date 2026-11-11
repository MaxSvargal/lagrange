defmodule Mix.Tasks.Gatehouse.Review.Benchmark do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Measures the review against recorded defects and clean commits"
  @moduledoc """
  Runs `mix gatehouse.review`'s sources over each corpus row in a scratch
  clone (`Gatehouse.Review.Benchmark`) and prints per source the defects
  caught and the false alarms on clean commits, then `warned` naming each
  defect the baseline caught and a source now misses, or `ok`. It exits 0.
  `--write-baseline` records this run's catches as the baseline.

      mix gatehouse.review.benchmark [--corpus PATH] [--baseline PATH] [--source NAME]... [--write-baseline]

  The corpus defaults to `docs/measurements/review/corpus.tsv` and the
  baseline to `baseline.tsv` beside it.
  """
  use Mix.Task

  alias Gatehouse.Review
  alias Gatehouse.Review.Benchmark

  @switches [corpus: :string, baseline: :string, source: :keep, write_baseline: :boolean]

  @impl Mix.Task
  def run(argv) do
    {opts, _} = OptionParser.parse!(argv, strict: @switches)
    root = Gatehouse.Config.root()
    corpus = Path.expand(opts[:corpus] || "docs/measurements/review/corpus.tsv", root)

    baseline =
      Path.expand(opts[:baseline] || Path.join(Path.dirname(corpus), "baseline.tsv"), root)

    settings = Review.settings(root)

    only =
      case Keyword.get_values(opts, :source) do
        [] -> []
        names -> [only: Enum.map(names, &String.to_atom/1)]
      end

    results =
      Benchmark.run(root, Benchmark.read(corpus),
        review: fn dir, base -> Review.run(dir, [base: base, settings: settings] ++ only) end
      )

    IO.write(Benchmark.report(results, Benchmark.read_baseline(baseline)))

    if opts[:write_baseline] do
      File.write!(baseline, Benchmark.baseline(results))
      Mix.shell().info("Baseline written to #{Path.relative_to(baseline, root)}.")
    end
  end
end
