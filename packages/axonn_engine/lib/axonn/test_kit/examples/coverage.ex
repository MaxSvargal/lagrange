if Mix.env() == :test do
  defmodule Axonn.Examples.Coverage do
    @moduledoc """
    The declarations with outcomes that no loaded companion covers
    (`verification/FR-003`).
    """
    @moduledoc tier: :internal

    alias Axonn.Examples.Info
    alias Axonn.Resource.Verification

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
      for domain <- Axonn.Config.get_env(app, :ash_domains, []),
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
