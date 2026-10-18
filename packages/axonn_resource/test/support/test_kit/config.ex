defmodule Axonn.TestKit.Config do
  @moduledoc """
  Configuration for one test (`testing/FR-025`): what `Axonn.Config` reads in
  the test process and the processes it starts, and in no other test.
  """

  @doc """
  Sets each `{key, value}` of `entries` under `app` for the calling process,
  over any value set before. Nothing to restore: it ends with the process.
  """
  @spec with_config(atom(), Enumerable.t()) :: :ok
  def with_config(app, entries) when is_atom(app) do
    key = {Axonn.Config, app}
    Process.put(key, Map.merge(Process.get(key, %{}), Map.new(entries)))
    :ok
  end
end
