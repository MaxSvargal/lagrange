defmodule LagrangeTestKit.Laws do
  @moduledoc """
  `use LagrangeTestKit.Laws, domains: [Domain]` in a test module runs, for
  each resource of the domains, every law of every kit that covers an
  extension the resource uses (`testing/FR-1267`), one test per law tagged
  with its subject key `"<Resource>/<law key>"` and, as `derived:`, its declaration
  (`testing/FR-1271`). The module names no kit:
  kits are found by `LagrangeTestKit.Kit`.

  `assert_laws/2` is the same in one call inside a test (`testing/FR-1264`):
  each kit that answers `c:LagrangeTestKit.Kit.assert_laws/2` runs every derived
  law of the domains.
  """
  @moduledoc tier: :public

  alias LagrangeTestKit.Kit

  defmacro __using__(opts) do
    domains = opts |> Keyword.fetch!(:domains) |> Enum.map(&Macro.expand(&1, __CALLER__))
    case_opts = Keyword.delete(opts, :domains)

    tests =
      for law <- plan(domains) do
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

    quote do
      use ExUnit.Case, unquote(case_opts)
      unquote_splicing(tests)
    end
  end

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
        law <- Kit.laws_for(resource, kits),
        do: law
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
