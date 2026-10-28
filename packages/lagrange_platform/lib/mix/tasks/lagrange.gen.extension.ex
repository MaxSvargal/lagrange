defmodule Mix.Tasks.Lagrange.Gen.Extension do
  use Boundary, classify_to: Lagrange.Platform.Starter
  @shortdoc "Scaffolds a package that contributes to a product as a Lagrange.Extension"

  @moduledoc """
  Scaffolds the package `APP` at `DIR` (default `packages/APP`)
  (`platform/FR-072`): its `mix.exs`, `<Module>.Extension` implementing
  `Lagrange.Extension`, `CHANGELOG.md`, `usage-rules.md` and a README naming
  its spec namespace.

      mix lagrange.gen.extension APP [--path DIR] [--capability NAME] [--packages DIR]

  `--capability` is the spec namespace (default `APP` dasherized, without
  `lagrange_`); `--packages` takes the framework's packages by path from
  `DIR`, relative to the new package, instead of from Hex.
  """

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
        Mix.raise("Usage: mix lagrange.gen.extension APP [--path DIR] [--capability NAME] [--packages DIR]")
    end
  end

  @doc "Each file of the package `app`, by its path inside the package."
  @spec files(String.t(), keyword()) :: %{String.t() => String.t()}
  def files(app, opts \\ []) do
    module = Macro.camelize(app)
    path = Macro.underscore(module)
    capability = opts[:capability] || app |> String.replace_prefix("lagrange_", "") |> String.replace("_", "-")
    assigns = [app: app, module: module, capability: capability, deps: dep(opts[:packages])]
    root = Path.join(:code.priv_dir(:lagrange_platform), "templates/extension")

    for template <- Path.wildcard(Path.join(root, "**/*.eex")), into: %{} do
      file = template |> Path.relative_to(root) |> String.replace("__path__", path)
      {String.replace_suffix(file, ".eex", ""), EEx.eval_file(template, assigns: assigns)}
    end
  end

  defp dep(nil), do: ~s({:lagrange_resource, "~> 0.1"})
  defp dep(packages), do: ~s({:lagrange_resource, path: "#{Path.join(packages, "lagrange_resource")}"})
end
