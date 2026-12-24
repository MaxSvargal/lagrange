defmodule Mix.Tasks.Lagrange.Codegen do
  use Boundary, classify_to: Lagrange.Platform.Migrations
  @shortdoc "Runs ash.codegen once for each migration layer"

  @moduledoc """
  Runs `ash.codegen` once for each layer `Lagrange.Platform.Migrations.paths/1`
  returns, with that layer's `ash_domains`, `priv/resource_snapshots` and
  `priv/repo/migrations` (`platform/FR-330`). The product layer also takes the
  domains of each running extension with no `migrations_path/0`. A layer
  fetched under `deps/` is checked, and its drift is reported by package name,
  never written. What a run writes has a table's columns and keys before the
  foreign keys that point at them.

      mix lagrange.codegen [NAME] [ARGS]
  """
  @moduledoc tier: :public

  use Mix.Task

  @requirements ["app.config"]

  @impl Mix.Task
  def run(args) do
    codegen = Mix.Task.get!("ash.codegen")
    sources = Map.put(Mix.Project.deps_paths(), Mix.Project.config()[:app], File.cwd!())

    Lagrange.Platform.Release.repo()
    |> layers(Map.merge(sources, Mix.Project.apps_paths() || %{}), Mix.Project.deps_path())
    |> run_layers(args, &codegen.run/1)
  end

  @doc false
  @spec layers(module(), %{atom() => Path.t()}, Path.t()) :: [map()]
  def layers(repo, sources, deps_path) do
    own = repo.config()[:otp_app]
    deps = Path.expand(deps_path) <> "/"

    for dir <- Lagrange.Platform.Migrations.paths(repo),
        {app, source} when app != nil <- [owner(dir, sources)],
        domains = Application.get_env(app, :ash_domains, []) ++ joined(app == own),
        domains != [] do
      %{
        app: app,
        source: source,
        domains: domains,
        check?: String.starts_with?(source, deps)
      }
    end
  end

  @doc false
  @spec run_layers([map()], [String.t()], ([String.t()] -> term())) :: :ok
  def run_layers(layers, args, codegen) do
    Enum.each(layers, &run_layer(&1, args, codegen))
  end

  defp run_layer(%{check?: false} = layer, args, codegen) do
    before = migrations(layer.source)
    codegen.(args ++ argv(layer, layer.source))
    Lagrange.Platform.MigrationOrder.fix(migrations(layer.source) -- before)
  end

  defp run_layer(%{app: app, source: source} = layer, args, codegen) do
    scratch =
      Path.join(
        System.tmp_dir!(),
        "lagrange_codegen-#{System.pid()}-#{:rand.uniform(1_000_000_000)}"
      )

    priv = Path.join(source, "priv")
    File.mkdir_p!(scratch)
    if File.dir?(priv), do: File.cp_r!(priv, Path.join(scratch, "priv"))

    try do
      codegen.(args ++ ["--check" | argv(layer, scratch)])
    rescue
      error in Mix.Error ->
        Mix.shell().error(
          "#{app} has pending migrations under #{Path.relative_to_cwd(source)}; " <>
            "a fetched layer is checked, not written. Upgrade #{app} or report it to " <>
            "its maintainers.\n\n" <> Exception.message(error)
        )
    after
      File.rm_rf!(scratch)
    end
  end

  defp migrations(source), do: Path.wildcard(Path.join(source, "priv/repo/migrations/*.exs"))

  defp argv(layer, root),
    do: [
      "--domains",
      Enum.map_join(layer.domains, ",", &inspect/1),
      "--snapshot-path",
      Path.join(root, "priv/resource_snapshots"),
      "--migration-path",
      Path.join(root, "priv/repo/migrations")
    ]

  defp owner(dir, sources) do
    dir = Path.expand(dir)

    matches =
      for {app, source} <- sources,
          is_atom(app) and app != nil,
          source = Path.expand(source),
          String.starts_with?(dir, source <> "/") or built?(app, dir),
          do: {app, source}

    Enum.max_by(matches, fn {_app, source} -> String.length(source) end, fn -> {nil, nil} end)
  end

  defp built?(app, dir),
    do:
      :code.lib_dir(app) != {:error, :bad_name} and
        Application.app_dir(app, "priv/repo/migrations") == dir

  defp joined(false), do: []

  defp joined(true) do
    with {:ok, product} <- Lagrange.Config.fetch_env(:lagrange_kernel, :product),
         true <-
           Code.ensure_loaded?(product) and function_exported?(product, :spark_dsl_config, 0) do
      for {extension, _options} <- Lagrange.Platform.Application.extensions(product),
          Lagrange.Extension.get(extension, :migrations_path) == nil,
          domain <- Lagrange.Extension.get(extension, :ash_domains) || [],
          do: domain
    else
      _ -> []
    end
  end
end
