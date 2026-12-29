defmodule Gatehouse.Tree do
  @moduledoc """
  A tree copy that is whole or absent and keeps mtimes, by
  `priv/bin/gatehouse-clone-tree` (`testing/FR-2057`).
  """

  @doc "Copies the tree `from` to the absent `to`; a failed copy leaves no `to`."
  @spec clone(Path.t(), Path.t()) :: :ok | {:error, String.t()}
  def clone(from, to) do
    case Gatehouse.Clone.copy(from, to) do
      {_, 0} -> :ok
      {output, _} -> {:error, output}
    end
  end
end
