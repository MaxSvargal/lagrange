defmodule Gatehouse.OpenSpec.AshVerify.CoverageRegistry do
  @moduledoc """
  A product's list of coverage keys, which a contract's `coverage_keys` are
  graded against (`verification/FR-1221`). A product names its module under
  `openspec: [ash_verify: [coverage_registry: MODULE]]`.
  """
  @moduledoc tier: :public

  @doc "The keys the project at `root` registers, or why they cannot be read."
  @callback keys(root :: Path.t()) :: {:ok, [String.t()]} | {:unavailable, String.t()}

  @doc false
  @spec unknown(map(), {:ok, [String.t()]} | {:unavailable, String.t()} | nil) ::
          {unknown :: [String.t()], notes :: [String.t()]}
  def unknown(contract, {:ok, keys}) do
    {for(key <- List.wrap(contract["coverage_keys"]), key not in keys, do: label(key)), []}
  end

  def unknown(_contract, {:unavailable, reason}),
    do: {[], ["coverage_keys: not graded, the registry is unavailable: #{reason}"]}

  def unknown(_contract, nil), do: {[], []}

  defp label(key) when is_binary(key), do: key
  defp label(key), do: inspect(key)
end
