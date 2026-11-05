defmodule Lagrange.Hosting.Publish.Walker do
  @moduledoc """
  The port an admitted deployment is walked through (`sandbox/FR-115`): the
  platform admits the row, and the flow that runs `Lagrange.Hosting.Publish.Steps`
  belongs to the layer above. Named at `config :lagrange_hosting, Lagrange.Hosting.Publish,
  walker: Module`.
  """
  @moduledoc tier: :extension

  @doc "Starts the walk of the deployment `snapshot` names."
  @callback start(snapshot :: map(), scope :: term()) :: :ok | {:error, term()}

  @doc "The configured walker, or raises naming the missing key."
  @spec module!() :: module()
  def module! do
    case :lagrange_hosting
         |> Lagrange.Config.get_env(Lagrange.Hosting.Publish, [])
         |> Keyword.get(:walker) do
      module when is_atom(module) and not is_nil(module) ->
        module

      _unset ->
        raise ArgumentError,
              "config :lagrange_hosting, Lagrange.Hosting.Publish, walker: is not set; an admitted " <>
                "deployment has nothing to walk it"
    end
  end
end
