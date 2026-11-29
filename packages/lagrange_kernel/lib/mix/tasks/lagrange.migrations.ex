defmodule Mix.Tasks.Lagrange.Migrations do
  use Boundary, classify_to: Lagrange.Platform.Migrations
  @shortdoc "Lists the product's migrations over every layer"

  @moduledoc """
  Runs `ecto.migrations` on the product's repo with one `--migrations-path`
  for each directory of `Lagrange.Platform.Migrations.paths/1`
  (`platform/FR-329`).

      mix lagrange.migrations [--migrations-path DIR ...]

  `--migrations-path`, repeatable, replaces the list.
  """
  @moduledoc tier: :public

  use Mix.Task

  @requirements ["app.config"]

  @impl Mix.Task
  def run(args), do: Mix.Task.rerun("ecto.migrations", ecto_args(args))

  @doc false
  @spec ecto_args([String.t()]) :: [String.t()]
  def ecto_args(args) do
    repo = Lagrange.Platform.Release.repo()
    {given, _rest, _invalid} = OptionParser.parse(args, switches: [migrations_path: :keep])

    paths =
      if Keyword.has_key?(given, :migrations_path),
        do: [],
        else: repo |> Lagrange.Platform.Migrations.paths() |> Enum.filter(&File.dir?/1)

    ["--repo", inspect(repo)] ++ Enum.flat_map(paths, &["--migrations-path", &1]) ++ args
  end
end
