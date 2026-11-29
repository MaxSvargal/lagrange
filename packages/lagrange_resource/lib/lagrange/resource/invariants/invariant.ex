defmodule Lagrange.Resource.Invariants.Invariant do
  @moduledoc "One declared `invariant` (`platform/FR-127`), as an `enforce` callback and a `scan` receive it."
  @moduledoc tier: :public

  defstruct [
    :name,
    :resource,
    :on,
    :holds,
    :after,
    :keys,
    :enforce,
    :explain,
    :scan,
    __identifier__: nil,
    __spark_metadata__: nil
  ]

  @type enforcement :: :refuse | :report | :off

  @type t :: %__MODULE__{
          name: atom(),
          resource: module(),
          on: module(),
          holds: term(),
          after: [atom()],
          keys: {module(), atom()} | nil,
          enforce: enforcement() | {module(), atom()},
          explain: String.t(),
          scan: module() | nil
        }

  @doc "The subject key: `<Resource>.<invariant>`."
  @spec subject(t()) :: String.t()
  def subject(%__MODULE__{resource: resource, name: name}), do: "#{inspect(resource)}.#{name}"

  # What `enforce` answers for `tenant`, resolved on each call (`platform/FR-128`).
  @doc false
  @spec enforcement(t(), term()) :: enforcement()
  def enforcement(%__MODULE__{enforce: {module, fun}} = invariant, tenant) do
    case apply(module, fun, [tenant, invariant]) do
      answer when answer in [:refuse, :report, :off] ->
        answer

      other ->
        raise ArgumentError,
              "#{inspect(module)}.#{fun}/2 answered #{inspect(other)} for #{subject(invariant)}; " <>
                "an enforcement is :refuse, :report or :off"
    end
  end

  def enforcement(%__MODULE__{enforce: enforce}, _tenant), do: enforce

  @doc "Whether any tenant's enforcement can be `:report`."
  @spec reports?(t()) :: boolean()
  def reports?(%__MODULE__{enforce: enforce}), do: enforce not in [:refuse, :off]
end
