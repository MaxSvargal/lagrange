if Mix.env() == :test do
  defmodule Lagrange.Examples.Coverage do
    @moduledoc """
    The declarations with outcomes that no loaded companion covers
    (`verification/FR-003`).
    """
    use Boundary, top_level?: true, deps: [Lagrange.Resource.Verification]
    @moduledoc tier: :internal

    alias Lagrange.Examples.Info
    alias Lagrange.Resource.Verification

    @doc "The subject keys of `resources`' declared outcomes no companion in `companions` covers."
    @spec uncovered([module()], [module()]) :: [String.t()]
    def uncovered(resources, companions) do
      covered = MapSet.new(companions, &Info.subject/1)

      for resource <- resources,
          Verification.Info.verified?(resource),
          %{action: action} <- Verification.Info.outcomes(resource),
          {resource, action} not in covered do
        Info.key({resource, action})
      end
    end

    @doc false
    @spec resources(atom()) :: [module()]
    def resources(app) do
      for domain <- Lagrange.Config.get_env(app, :ash_domains, []),
          resource <- Ash.Domain.Info.resources(domain),
          do: resource
    end

    @doc false
    @spec companions() :: [module()]
    def companions do
      for {module, _} <- :code.all_loaded(), Info.companion?(module), do: module
    end
  end
end
