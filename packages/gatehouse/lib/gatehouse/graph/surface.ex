defmodule Gatehouse.Graph.Surface do
  @moduledoc """
  The framework's public surface (`verification/FR-067`): every `module` row
  of the `api.snapshot` and `test_kit.snapshot` (`testing/FR-928`) of each
  resolved dependency that has one. A product names a framework module only
  when the surface lists it.
  """

  alias Gatehouse.Graph.References

  @elixir [:elixir, :mix, :ex_unit, :eex, :iex, :logger]

  @doc "The directories of `paths`, the resolved dependencies by default, that hold an `api.snapshot`."
  def packages(paths \\ Map.values(Mix.Project.deps_paths())),
    do: paths |> Enum.filter(&File.regular?(Path.join(&1, "api.snapshot"))) |> Enum.sort()

  @doc "The modules the `api.snapshot` and `test_kit.snapshot` of each of `packages` list."
  def modules(packages) do
    for package <- packages,
        snapshot = Path.join(package, "{api,test_kit}.snapshot"),
        file <- Path.wildcard(snapshot),
        "module " <> name <- file |> File.read!() |> String.split("\n"),
        into: MapSet.new(),
        do: Module.concat([String.trim(name)])
  end

  @doc "The root namespaces of `modules`, those Elixir itself ships left out."
  def namespaces(modules) do
    for module <- modules,
        root = Module.concat([hd(Module.split(module))]),
        Application.get_application(root) not in @elixir,
        uniq: true,
        do: root
  end

  @doc "The modules the `lib` and `test_kit` of each of `packages` define."
  def defined(packages) do
    for package <- packages,
        path <- Path.wildcard(Path.join(package, "{lib,test_kit}/**/*.ex")),
        module <- References.defined(path),
        into: MapSet.new(),
        do: module
  end
end
