defmodule Lagrange.Resource.Effects.Declared do
  @moduledoc "One `effect` declaration (`platform/FR-021`)."
  @moduledoc tier: :internal
  defstruct [:name, :on, :run, :key, :payload, :when, retry: 5, __spark_metadata__: nil]

  @type t :: %__MODULE__{
          name: atom(),
          on: [atom()],
          run: module(),
          key: term(),
          payload: term(),
          when: term(),
          retry: pos_integer()
        }
end
