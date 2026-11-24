defmodule Lagrange.Resource.Invariants.Scan do
  @moduledoc """
  A condition that holds at every position of a history, which one query over
  current rows cannot express. Named by an invariant's `scan:`.
  """
  @moduledoc tier: :extension

  alias Lagrange.Resource.Invariants.Invariant

  @doc """
  The broken rows among `keys`, or of every row of `tenant` with `:all`: the
  row's key and the values that break it.
  """
  @callback violations(Invariant.t(), tenant :: term(), keys :: [term()] | :all) ::
              [%{key: term(), values: map()}]
end
