defmodule Axonn.TestKit.Config do
  @moduledoc """
  Configuration for one test (`testing/FR-025`): what `Axonn.Config` reads in
  the test process and the processes it starts, and in no other test.
  """

  @doc """
  Sets each `{key, value}` of `entries` under `app` for the calling process,
  over any value set before. Nothing to restore: it ends with the process.
  In an `async: false` test the values also reach the processes the
  application started, which have no `$callers` back to it, as its sandbox's
  shared mode lends its connection.
  """
  @spec with_config(atom(), Enumerable.t()) :: :ok
  def with_config(app, entries) when is_atom(app) do
    key = {Axonn.Config, app}
    Process.put(key, Map.merge(Process.get(key, %{}), Map.new(entries)))
    share()
  end

  @doc "Makes each of `keys` under `app` read as unset for the calling process."
  @spec without_config(atom(), [term()]) :: :ok
  def without_config(app, keys) when is_atom(app) and is_list(keys),
    do: with_config(app, Map.new(keys, &{&1, {Axonn.Config, :unset}}))

  @doc """
  `ExUnit.Callbacks.on_exit/1` with the calling test's configuration: the
  callback runs in ExUnit's exit handler, which sees no value `with_config/2`
  set in the test process.
  """
  @spec on_exit((-> term())) :: :ok
  def on_exit(fun) when is_function(fun, 0) do
    entries = for {{Axonn.Config, _app} = key, values} <- Process.get(), do: {key, values}

    ExUnit.Callbacks.on_exit(fn ->
      Enum.each(entries, fn {key, values} -> Process.put(key, values) end)
      fun.()
    end)
  end

  defp share do
    with {module, _test} <- Process.get(:"$process_label"),
         true <- function_exported?(module, :__ex_unit__, 1),
         %{async?: false} <- module.__ex_unit__(:config),
         pid when pid != self() <- Process.whereis(Axonn.Config.Shared) do
      if pid, do: Process.unregister(Axonn.Config.Shared)
      Process.register(self(), Axonn.Config.Shared)
    end

    :ok
  end
end
