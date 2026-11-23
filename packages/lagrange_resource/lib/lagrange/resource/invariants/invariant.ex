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
end
