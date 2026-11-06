defmodule Mix.Tasks.Lagrange.Gen.Extension do
  use Boundary, classify_to: Lagrange.Platform.Starter
  @shortdoc "Scaffolds a package that contributes to a product as a Lagrange.Extension"

  @moduledoc """
  Scaffolds the package `APP` at `DIR` (default `packages/APP`)
  (`platform/FR-072`): its `mix.exs`, `<Module>.Extension` implementing
  `Lagrange.Extension`, its `mix igniter.install APP` task and that task's
  test (`platform/FR-074`), `CHANGELOG.md`, `usage-rules.md` and a README
  naming its spec namespace.

      mix lagrange.gen.extension APP [--path DIR] [--capability NAME] [--packages DIR]

  `--capability` is the spec namespace (default `APP` dasherized, without
  `lagrange_`); `--packages` takes the framework's packages by path from
  `DIR`, relative to the new package, instead of from Hex.
  """
  @moduledoc tier: :public

  use Mix.Task

  @switches [path: :string, capability: :string, packages: :string]

  @impl Mix.Task
  def run(argv) do
    case OptionParser.parse(argv, strict: @switches) do
      {opts, [app], []} ->
        root = opts[:path] || Path.join("packages", app)

        for {path, contents} <- files(app, opts),
            do: Mix.Generator.create_file(Path.join(root, path), contents)

      _invalid ->
        Mix.raise(
          "Usage: mix lagrange.gen.extension APP [--path DIR] [--capability NAME] [--packages DIR]"
        )
    end
  end

  @doc false
  @spec files(String.t(), keyword()) :: %{String.t() => String.t()}
  def files(app, opts \\ []) do
    module = Macro.camelize(app)
    path = Macro.underscore(module)

    capability =
      opts[:capability] ||
        app |> String.replace_prefix("lagrange_", "") |> String.replace("_", "-")

    root = Path.join(:code.priv_dir(:lagrange_kernel), "templates/extension")

    for template <- Path.wildcard(Path.join(root, "**/*")), File.regular?(template), into: %{} do
      file =
        template
        |> Path.relative_to(root)
        |> String.replace("__path__", path)
        |> String.replace("__app__", app)

      source =
        template
        |> File.read!()
        |> String.replace("MyApp", module)
        |> String.replace("my_app", app)
        |> String.replace("MY_APP_CAPABILITY", capability)
        |> String.replace("      MY_APP_DEPS", deps(opts[:packages]))

      {file, source}
    end
  end

  defp deps(packages) do
    Enum.map_join(
      [
        dep(:lagrange_resource, packages),
        dep(:lagrange_kernel, packages),
        ~s({:igniter, "~> 0.6", optional: true})
      ],
      ",\n",
      &("      " <> &1)
    )
  end

  defp dep(package, nil), do: ~s({:#{package}, "~> 0.1"})

  defp dep(package, packages),
    do: ~s({:#{package}, path: "#{Path.join(packages, to_string(package))}"})
end
