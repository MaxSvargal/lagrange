defmodule Mix.Tasks.Gatehouse.Review do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Prints one report on what a diff can break"
  @moduledoc """
  Runs the `review: [sources:]` of `.gatehouse.exs` on the working tree
  against a base and prints one report (`Gatehouse.Review`). It exits 0
  whatever the report finds.

      mix gatehouse.review [--base REF] [--change NAME] [--source NAME]... [--format markdown|json]
  """
  use Mix.Task

  @switches [base: :string, change: :string, source: :keep, format: :string]

  @impl Mix.Task
  def run(argv) do
    {opts, _} = OptionParser.parse!(argv, strict: @switches)
    root = Gatehouse.Config.root()

    only =
      case Keyword.get_values(opts, :source) do
        [] -> nil
        names -> Enum.map(names, &String.to_atom/1)
      end

    report =
      Gatehouse.Review.run(
        root,
        Keyword.take(opts, [:base, :change]) ++ if(only, do: [only: only], else: [])
      )

    case opts[:format] || "markdown" do
      "json" -> IO.puts(Gatehouse.Review.json(report))
      "markdown" -> IO.write(Gatehouse.Review.markdown(report))
      other -> Mix.raise("--format is markdown or json, got #{inspect(other)}")
    end
  end
end
