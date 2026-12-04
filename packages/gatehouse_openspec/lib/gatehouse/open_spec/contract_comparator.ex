defmodule Gatehouse.OpenSpec.ContractComparator do
  @moduledoc """
  Judges whether an amended contract keeps what was approved
  (`verification/FR-1212`): `section/3` compares an approved top-level key
  of `contract.yaml` with the proposed value, `test_file/3` an approved
  file under `contract/` with the proposed text. Each returns `:additive`
  or `{:narrower, reason}`. A product names its own module in
  `openspec: [contract_comparator:]`; the default is
  `Gatehouse.OpenSpec.ContractComparator.Lines`.
  """
  @moduledoc tier: :public

  @type verdict :: :additive | {:narrower, String.t()}

  @callback section(key :: String.t(), approved :: term(), proposed :: term()) :: verdict()
  @callback test_file(path :: String.t(), approved :: String.t(), proposed :: String.t()) ::
              verdict()
end
