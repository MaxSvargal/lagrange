defmodule Gatehouse.Tree do
  @moduledoc """
  A tree copy that is whole or absent and keeps mtimes, by
  `priv/bin/gatehouse-clone-tree` (`testing/FR-2057`).
  """

  @doc false
  @spec clone(Path.t(), Path.t()) :: :ok | {:error, String.t()}
  def clone(from, to) do
    script = Application.app_dir(:gatehouse, "priv/bin/gatehouse-clone-tree")

    case System.cmd(script, [from, to], stderr_to_stdout: true) do
      {_, 0} -> :ok
      {output, _} -> {:error, output}
    end
  end
end
