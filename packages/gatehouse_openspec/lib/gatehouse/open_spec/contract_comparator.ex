defmodule Gatehouse.OpenSpec.ContractComparator do
  @moduledoc """
  Judges whether an amended contract only widens the approved one
  (`verification/FR-1212`): a top-level key's two values, and a contract
  test file's two texts. `openspec: [contract_comparator:]` names the
  module; `Gatehouse.OpenSpec.ContractComparator.Lines` is the default.
  """
  @moduledoc tier: :public

  @type verdict :: :additive | {:narrower, String.t()}

  @doc "The approved and proposed values of the top-level `key`."
  @callback section(key :: String.t(), approved :: term(), proposed :: term()) :: verdict()

  @doc "The approved and proposed texts of the contract test file at `path`."
  @callback test_file(path :: String.t(), approved :: String.t(), proposed :: String.t()) ::
              verdict()
end
