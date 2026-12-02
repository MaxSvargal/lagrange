defmodule LagrangeGen.GateDefaults do
  @moduledoc """
  The framework's rows of a product's `.gatehouse.exs`, supplied as defaults
  through `extensions:` (`gates/FR-067`): `source_rules: [http:, owner:,
  stages:, hygiene: [rows:], exclude:]` and `openspec: [upstream:]`. Each path
  comes from `Mix.Project.deps_paths/0`, relative to the project root, so it
  follows `LAGRANGE_PATH`. A product writes only its own keys, such as
  `source_rules: [owner: [key:]]`; any key it writes wins. Outside a Mix
  project it supplies nothing.
  """
  @moduledoc tier: :public

  @doc "The rows for the current Mix project; `[]` outside one."
  @spec defaults() :: keyword()
  def defaults do
    if Code.ensure_loaded?(Mix.Project) and Process.whereis(Mix.ProjectStack) != nil and
         Mix.Project.get() != nil do
      rows(Path.dirname(Mix.Project.project_file()), Mix.Project.deps_paths())
    else
      []
    end
  end

  @doc "The rows for a project at `root` whose dependencies sit at `deps`."
  @spec rows(Path.t(), %{atom() => Path.t()}) :: keyword()
  def rows(root, deps) do
    source_rules =
      [
        exclude: [
          ~r{(^|/)packages/(?:[^/]+/lib/lagrange/test_kit|lagrange_test_kit_web/lib|lagrange_test_kit/lib)/}
        ],
        http: file(deps, :lagrange_kernel, "lib/lagrange/http.ex", root, &{Lagrange.Http, &1}),
        owner: file(deps, :lagrange_resource, "lib/lagrange/owner.ex", root, &owner/1),
        stages: deps[:lagrange_engine] && stages(),
        hygiene: [rows: LagrangeGen.TestHygiene]
      ]
      |> Enum.reject(fn {_key, value} -> is_nil(value) end)

    case checkout(deps) do
      nil -> [source_rules: source_rules]
      dir -> [source_rules: source_rules, openspec: [upstream: [relative(dir, root)]]]
    end
  end

  defp owner(file), do: [module: Lagrange.Owner, file: file]

  defp stages do
    [
      runner: Lagrange.Engine.StageRunner,
      supervisor: Lagrange.Engine.StageSupervisor,
      stop: "Lagrange.Engine.Test.stop_started_by"
    ]
  end

  defp file(deps, app, path, root, row) do
    case deps[app] do
      nil -> nil
      dir -> row.(relative(Path.join(dir, path), root))
    end
  end

  defp checkout(deps) do
    Enum.find_value([:lagrange_gen, :lagrange_kernel, :lagrange_resource], fn app ->
      with dir when is_binary(dir) <- deps[app],
           "packages" <- dir |> Path.expand() |> Path.dirname() |> Path.basename() do
        dir |> Path.expand() |> Path.dirname() |> Path.dirname()
      else
        _other -> nil
      end
    end)
  end

  defp relative(path, root),
    do: Path.relative_to(Path.expand(path), Path.expand(root), force: true)
end
