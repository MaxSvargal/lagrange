defmodule Axonn.Promoted.SplitTheFrameworkIntoItsOwnRepo.PackageNamesItsDependenciesTest do
  @moduledoc """
  Promoted out of the archived change split-the-framework-into-its-own-repo.

  `platform/FR-067/S1`, `S2` -- a package's lib names only modules its own
  package, a production dependency, or a guarded optional dependency
  defines, and never a module defined under a package's test tree; an app's
  configured `ash_domains` are its own package's.
  """
  use ExUnit.Case, async: true

  @moduletag closure: :tree

  alias Gatehouse.Graph.References

  @root Path.expand("../../../..", __DIR__)
  @kinds [:prod, :optional, :test]

  setup_all do
    packages =
      for mix <- Path.wildcard(Path.join(@root, "packages/*/mix.exs")),
          do: mix |> Path.dirname() |> Path.basename()

    lib = defined(packages, "lib/**/*.ex")
    test = defined(packages, "test/**/*.{ex,exs}")

    namespaces =
      (Map.keys(lib) ++ Map.keys(test))
      |> Enum.map(&(&1 |> Module.split() |> hd() |> String.to_atom()))
      |> Enum.uniq()

    %{
      packages: packages,
      lib: lib,
      test_support: test,
      namespaces: namespaces,
      declaration: Ops.Layers.declaration(@root)
    }
  end

  @tag scenario: "platform/FR-067/S1"
  test "every module a package's lib names is its own, a production dependency's or a guarded optional one's",
       %{packages: packages, lib: lib, namespaces: namespaces, declaration: declaration} do
    deps = Map.new(packages, &{&1, deps(&1, packages)})

    bad =
      for package <- packages,
          {path, names} <- names(package, namespaces),
          guarded <- [guarded(path, lib)],
          reach = reached(declaration, path),
          name <- Enum.reject(names, &(&1 in reach)),
          owners = owners(name, lib),
          owners != [],
          package not in owners,
          not Enum.any?(owners, &allowed?(deps[package], &1, guarded)),
          uniq: true,
          do: "#{Path.relative_to(path, @root)}: #{inspect(name)} (#{Enum.join(owners, ", ")})"

    assert bad == [], Enum.join(bad, "\n")
  end

  @tag scenario: "platform/FR-067/S2"
  test "no package's lib names a module defined under a package's test tree",
       %{
         packages: packages,
         lib: lib,
         test_support: test,
         namespaces: namespaces,
         declaration: declaration
       } do
    bad =
      for package <- packages,
          {path, names} <- names(package, namespaces),
          reach = reached(declaration, path),
          name <- Enum.reject(names, &(&1 in reach)),
          Map.has_key?(test, name),
          not Map.has_key?(lib, name),
          uniq: true,
          do: "#{Path.relative_to(path, @root)}: #{inspect(name)}"

    assert bad == [], Enum.join(bad, "\n")
  end

  @tag subject: "platform/FR-067/a-declared-reach-is-still-named"
  test "every `reaches` row in ops/layers.exs names what its file still names",
       %{namespaces: namespaces} do
    stale =
      for {file, {modules, _reason}} <- Ops.Layers.declaration(@root)[:reaches],
          names =
            Path.join(@root, file)
            |> References.walk(namespaces)
            |> References.full_names(namespaces),
          module <- modules,
          module not in names,
          do: "#{file}: #{inspect(module)}"

    assert stale == [], Enum.join(stale, "\n")
  end

  @tag subject: "platform/FR-067/an-app-s-ash-domains-are-its-own"
  test "a package config lists under each app's ash_domains only domains that package defines",
       %{lib: lib} do
    bad =
      for glob <- ["config/*.exs", "packages/*/config/*.exs"],
          path <- Path.wildcard(Path.join(@root, glob)),
          env <- [:dev, :test, :prod],
          {app, settings} <- Config.Reader.read!(path, env: env, target: :host),
          Keyword.keyword?(settings),
          domain <- Keyword.get(settings, :ash_domains, []),
          owners = Map.get(lib, domain, []),
          owners != [] and Atom.to_string(app) not in owners,
          uniq: true,
          do:
            "#{Path.relative_to(path, @root)}: #{app} names #{inspect(domain)} (#{Enum.join(owners, ", ")})"

    assert bad == [], Enum.join(bad, "\n")
  end

  @tag subject: "platform/FR-067/a-package-s-env-domains-are-its-own"
  test "a package's application env lists under ash_domains only domains that package defines",
       %{lib: lib} do
    bad =
      for path <- Path.wildcard(Path.join(@root, "packages/*/mix.exs")),
          package = path |> Path.dirname() |> Path.basename(),
          domain <- env_domains(path),
          package not in Map.get(lib, domain, []),
          do: "#{Path.relative_to(path, @root)}: #{inspect(domain)}"

    assert bad == [], Enum.join(bad, "\n")
  end

  defp env_domains(mix) do
    {_ast, domains} =
      mix
      |> File.read!()
      |> Code.string_to_quoted!()
      |> Macro.prewalk([], fn
        {:ash_domains, list} = node, found when is_list(list) ->
          {node, found ++ Enum.map(list, fn {:__aliases__, _, parts} -> Module.concat(parts) end)}

        node, found ->
          {node, found}
      end)

    domains
  end

  defp defined(packages, glob) do
    for package <- packages,
        path <- Path.wildcard(Path.join([@root, "packages", package, glob])),
        module <- References.defined(path),
        reduce: %{} do
      acc -> Map.update(acc, module, [package], &Enum.uniq([package | &1]))
    end
  end

  defp names(package, namespaces) do
    for path <- Path.wildcard(Path.join([@root, "packages", package, "lib/**/*.ex"])) do
      {path, path |> References.walk(namespaces) |> References.full_names(namespaces)}
    end
  end

  defp reached(declaration, path),
    do: Ops.Layers.reached(declaration, Path.relative_to(path, @root))

  defp owners(name, lib) do
    name
    |> Module.split()
    |> prefixes()
    |> Enum.find_value([], &Map.get(lib, Module.concat(&1)))
  end

  defp prefixes(parts) when length(parts) < 2, do: []
  defp prefixes(parts), do: [parts | prefixes(Enum.drop(parts, -1))]

  defp allowed?(deps, owner, guarded) do
    case deps[owner] do
      :prod -> true
      :optional -> owner in guarded
      _ -> false
    end
  end

  defp guarded(path, lib) do
    for [module] <-
          Regex.scan(~r/Code\.ensure_loaded\?\(([A-Z][\w.]*)\)/, File.read!(path),
            capture: :all_but_first
          ),
        module = Module.concat([module]),
        owner <- Map.get(lib, module) || owners(module, lib),
        uniq: true,
        do: owner
  end

  defp deps(package, packages) do
    source = File.read!(Path.join([@root, "packages", package, "mix.exs"]))

    for [tuple, dep] <- Regex.scan(~r/\{:([a-z_]+),[^}]*\}/, source),
        dep in packages,
        reduce: %{} do
      acc -> Map.update(acc, dep, kind(tuple), &stronger(&1, kind(tuple)))
    end
  end

  defp stronger(a, b), do: Enum.find(@kinds, &(&1 in [a, b]))

  defp kind(tuple) do
    cond do
      tuple =~ "optional: true" -> :optional
      tuple =~ ~r/only:\s*(:test|:dev|\[\s*:(dev|test)\s*(,\s*:(dev|test)\s*)?\])/ -> :test
      true -> :prod
    end
  end
end
