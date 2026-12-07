defmodule LagrangeTestKit.Config do
  @moduledoc """
  Configuration for one test (`testing/FR-025`): what a product's config
  reader returns in the test process and the processes it starts, and in no
  other test. The node's application environment is never written.
  """
  @moduledoc tier: :public

  @unset {__MODULE__, :unset}
  @shared __MODULE__.Shared

  @doc """
  Sets each `{key, value}` of `entries` under `app` for the calling process,
  over any value set before. Nothing to restore: it ends with the process.
  In an `async: false` test the values also reach the processes the
  application started, which have no `$callers` back to it, as its sandbox's
  shared mode lends its connection. Also the `config:` tag.
  """
  @spec with_config(atom(), Enumerable.t()) :: :ok
  def with_config(app, entries) when is_atom(app) do
    key = {__MODULE__, app}
    Process.put(key, Map.merge(Process.get(key, %{}), Map.new(entries)))
    share()
  end

  @doc "Makes each of `keys` under `app` read as unset for the calling process."
  @spec without_config(atom(), [term()]) :: :ok
  def without_config(app, keys) when is_atom(app) and is_list(keys),
    do: with_config(app, Map.new(keys, &{&1, @unset}))

  @doc """
  `ExUnit.Callbacks.on_exit/1` with the calling test's configuration: the
  callback runs in ExUnit's exit handler, which sees no value `with_config/2`
  set in the test process.
  """
  @spec on_exit((-> term())) :: :ok
  def on_exit(fun) when is_function(fun, 0) do
    entries = for {{__MODULE__, _app} = key, values} <- Process.get(), do: {key, values}

    ExUnit.Callbacks.on_exit(fn ->
      Enum.each(entries, fn {key, values} -> Process.put(key, values) end)
      fun.()
    end)
  end

  @doc false
  @spec unset() :: term()
  def unset, do: @unset

  @doc false
  @spec override(atom(), term()) :: {:ok, term()} | :unset | :error
  def override(app, key) do
    LagrangeTestKit.Owner.chain()
    |> Enum.concat([Process.whereis(@shared)])
    |> Enum.find_value(:error, &overridden(&1, app, key))
  end

  @doc false
  @spec overrides(atom()) :: map()
  def overrides(app) do
    LagrangeTestKit.Owner.chain()
    |> Enum.concat([Process.whereis(@shared)])
    |> Enum.reverse()
    |> Enum.reduce(%{}, &Map.merge(&2, entries(&1, app) || %{}))
  end

  @doc false
  @spec get_env(atom(), term(), term()) :: term()
  def get_env(app, key, default \\ nil) do
    case override(app, key) do
      {:ok, value} -> value
      :unset -> default
      :error -> Application.get_env(app, key, default)
    end
  end

  @doc false
  @spec ash_domains([atom()]) :: [module()]
  def ash_domains(apps) do
    apps
    |> Enum.sort()
    |> Enum.flat_map(fn app ->
      _loaded = Application.load(app)
      get_env(app, :ash_domains, [])
    end)
    |> Enum.uniq()
  end

  @doc false
  @spec inventory_gate?() :: boolean()
  def inventory_gate?, do: get_env(:lagrange_test_kit, :inventory) == :gate

  defp overridden(pid, app, key) when is_pid(pid) do
    case entries(pid, app) do
      %{^key => @unset} -> :unset
      %{^key => value} -> {:ok, value}
      _ -> nil
    end
  end

  defp overridden(_name, _app, _key), do: nil

  defp entries(pid, app) when is_pid(pid) do
    if pid == self() do
      Process.get({__MODULE__, app})
    else
      case Process.info(pid, {:dictionary, {__MODULE__, app}}) do
        {_key, :undefined} -> nil
        {_key, entries} -> entries
        nil -> nil
      end
    end
  end

  defp entries(_name, _app), do: nil

  defp share do
    with {module, _test} <- Process.get(:"$process_label"),
         true <- function_exported?(module, :__ex_unit__, 1),
         %{async?: false} <- module.__ex_unit__(:config),
         pid when pid != self() <- Process.whereis(@shared) do
      if pid, do: Process.unregister(@shared)
      Process.register(self(), @shared)
    end

    :ok
  end
end
