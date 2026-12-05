defmodule LagrangeTestKit.Laws do
  @moduledoc """
  `use LagrangeTestKit.Laws, domains: [Domain]` in a test module runs, for
  each resource of the domains, every law of every kit that covers an
  extension the resource uses (`testing/FR-1267`), one test per law tagged
  with its subject key `"<Resource>/<law key>"` and, as `derived:`, its declaration
  (`testing/FR-1271`). The module names no kit:
  kits are found by `LagrangeTestKit.Kit`. A resource no kit's law covers is one
  skipped test under its subject key, its reason naming the extensions no kit
  lists; a module with no law at all holds one failing test instead
  (`testing/FR-1641`).

  `assert_laws/2` is the same in one call inside a test (`testing/FR-1264`):
  each kit that answers `c:LagrangeTestKit.Kit.assert_laws/2` runs every derived
  law of the domains.
  """
  @moduledoc tier: :public

  alias LagrangeTestKit.Kit

  defmacro __using__(opts) do
    domains = opts |> Keyword.fetch!(:domains) |> Enum.map(&Macro.expand(&1, __CALLER__))
    case_opts = Keyword.delete(opts, :domains)

    {laws, uncovered} = domains |> plan() |> Enum.split_with(&Map.has_key?(&1, :kit))

    tests =
      if laws == [],
        do: [empty(domains, uncovered)],
        else: Enum.map(laws, &law/1) ++ Enum.map(uncovered, &skipped/1)

    quote do
      use ExUnit.Case, unquote(case_opts)
      unquote_splicing(tests)
    end
  end

  defp law(law) do
    quote do
      @tag subject: unquote(law.subject)
      @tag requirement: unquote(law.requirement)
      @tag derived: unquote(inspect(law.declaration))
      test unquote("#{law.subject} (#{inspect(law.kit)})") do
        LagrangeTestKit.Laws.run!(
          unquote(law.declaration),
          unquote(law.kit),
          unquote(law.extension),
          unquote(law.key)
        )
      end
    end
  end

  # A resource no kit's law covers: one skipped test under its subject key,
  # naming the extensions it uses that no kit lists (`testing/FR-1641`).
  defp skipped(%{uncovered: resource, extensions: extensions}) do
    reason = "no kit's law covers #{inspect(resource)}; #{extensions(extensions)}"

    quote do
      @tag subject: unquote(inspect(resource))
      @tag skip: unquote(reason)
      test unquote("#{inspect(resource)} (no law)") do
        :ok
      end
    end
  end

  # No resource of the domains has a law: one failing test, so the module
  # never passes empty (`testing/FR-1641`).
  defp empty(domains, uncovered) do
    used = uncovered |> Enum.flat_map(& &1.extensions) |> Enum.uniq()

    message =
      "no kit's law covers a resource of #{Enum.map_join(domains, ", ", &inspect/1)}; " <>
        extensions(used)

    quote do
      @tag subject: unquote(Enum.map_join(domains, ",", &inspect/1))
      test unquote("#{Enum.map_join(domains, ", ", &inspect/1)} (no law)") do
        flunk(unquote(message))
      end
    end
  end

  defp extensions([]), do: "each extension used has a kit, with no law for it"

  defp extensions(extensions),
    do: "no kit covers the extensions #{Enum.map_join(extensions, ", ", &inspect/1)}"

  @doc """
  Runs every derived law of `domains` through each kit that answers it; raises
  naming each kit that failed. `opts` are the kits' own.
  """
  @spec assert_laws(module() | [module()], keyword(), [module()]) :: :ok
  def assert_laws(domains, opts \\ [], kits \\ Kit.all()) do
    domains = List.wrap(domains)

    case for(kit <- kits, function_exported?(kit, :assert_laws, 2), do: kit) do
      [] -> raise ArgumentError, "no kit runs the laws of #{inspect(domains)}"
      kits -> kits |> Enum.flat_map(&failed(&1, domains, opts)) |> report()
    end
  end

  defp failed(kit, domains, opts) do
    kit.assert_laws(domains, opts)
    []
  rescue
    error in ExUnit.AssertionError -> ["#{inspect(kit)}: #{error.message}"]
  end

  defp report([]), do: :ok

  defp report(failures),
    do: raise(ExUnit.AssertionError, message: Enum.join(failures, "\n\n"))

  @doc false
  @spec plan([module()], [module()]) :: [map()]
  def plan(domains, kits \\ Kit.all()) do
    for domain <- domains,
        resource <- Ash.Domain.Info.resources(domain),
        entry <- entries(resource, kits),
        do: entry
  end

  defp entries(resource, kits) do
    case Kit.laws_for(resource, kits) do
      [] -> [%{uncovered: resource, extensions: Kit.uncovered(Kit.extensions_of(resource), kits)}]
      laws -> laws
    end
  end

  @doc false
  @spec run!(module(), module(), module(), atom()) :: term()
  def run!(declaration, kit, extension, key) do
    case Enum.find(kit.laws(extension), &(&1.key == key)) do
      nil ->
        raise ArgumentError,
              "#{inspect(kit)} has no law #{inspect(key)} for #{inspect(extension)}"

      law ->
        law.run.(declaration)
    end
  end
end
