defmodule Mix.Tasks.Gatehouse.Review do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Prints one report on what a diff can break"
  @moduledoc """
  Runs the `review: [sources:]` of `.gatehouse.exs` on the working tree
  against a base, prints one report (`Gatehouse.Review`) and appends its
  yield rows (`Gatehouse.Review.Yield`). It exits 0 whatever the report
  finds. `--yield` prints each rule's firings and acted-on count instead,
  naming the rules to remove.

      mix gatehouse.review [--base REF] [--change NAME] [--source NAME]... [--format markdown|json]
      mix gatehouse.review --yield
  """
  use Mix.Task

  alias Gatehouse.Review
  alias Gatehouse.Review.Yield

  @switches [base: :string, change: :string, source: :keep, format: :string, yield: :boolean]

  @impl Mix.Task
  def run(argv) do
    {opts, _} = OptionParser.parse!(argv, strict: @switches)
    root = Gatehouse.Config.root()
    path = Yield.path(root, Review.settings(root))

    if opts[:yield],
      do: IO.write(Yield.listing(Yield.rules(path))),
      else: review(root, path, opts)
  end

  defp review(root, path, opts) do
    only =
      case Keyword.get_values(opts, :source) do
        [] -> nil
        names -> Enum.map(names, &String.to_atom/1)
      end

    report =
      Review.run(
        root,
        Keyword.take(opts, [:base, :change]) ++ if(only, do: [only: only], else: [])
      )

    case opts[:format] || "markdown" do
      "json" -> IO.puts(Review.json(report))
      "markdown" -> IO.write(Review.markdown(report))
      other -> Mix.raise("--format is markdown or json, got #{inspect(other)}")
    end

    with path when is_binary(path) <- path,
         {:error, reason} <- Yield.record(path, root, report, Yield.branch(root)) do
      Mix.shell().error("gatehouse.review: yield rows not written to #{path}: #{inspect(reason)}")
    end
  end
end
