if Mix.env() == :test do
  defmodule Axonn.TestKit.State do
    @moduledoc """
    What a test declares in its tags (`testing/FR-039`): `config:` sets values
    `Axonn.Config` reads in the test and the processes it starts, `env:` the
    variables `Axonn.Env` reads there (`testing/FR-049`),
    `global_config:` sets an application's own environment for a serial test
    and restores it at exit, `telemetry:` attaches a handler that sends each
    event to the test, and `:tmp_dir` is removed when the test ends. A watcher
    process detaches the handlers and removes the directory once the test
    process is down. `Axonn.TestKit.Owner.start/1` calls `setup/1`; a module
    with no data case says `use Axonn.TestKit.State`.
    """

    @key {__MODULE__, :watcher}

    defmacro __using__(_opts) do
      quote do
        setup {Axonn.TestKit.State, :setup}
      end
    end

    @doc false
    @spec setup(map()) :: map()
    def setup(tags) do
      case Process.get(@key) do
        watcher when is_pid(watcher) ->
          Map.put(tags, :state_watcher, watcher)

        nil ->
          for {app, entries} <- tags[:config] || [],
              do: Axonn.TestKit.Config.with_config(app, entries)

          if env = tags[:env], do: Axonn.TestKit.Env.with_env(env)

          global(tags)
          test = self()
          handlers = for event <- events(tags[:telemetry]), do: attach(event, test, tags)
          watcher = watch(test, handlers, tmp_dir(tags))
          Process.put(@key, watcher)
          Map.put(tags, :state_watcher, watcher)
      end
    end

    @doc "The calling test's watcher as a context entry, or an empty map."
    @spec context() :: map()
    def context do
      case Process.get(@key) do
        watcher when is_pid(watcher) -> %{state_watcher: watcher}
        nil -> %{}
      end
    end

    @doc false
    def handle_event(event, measurements, metadata, %{test: test, async?: async?}) do
      if not async? or test in reach(),
        do: send(test, {:telemetry, event, measurements, metadata})
    end

    @doc """
    Sets each `{key, value}` of `entries` in `app`'s own environment for a
    serial test, for a key `Axonn.Config` does not read, and restores it
    when the test exits.
    """
    @spec global_config(atom(), Enumerable.t()) :: :ok
    def global_config(app, entries) when is_atom(app) do
      if async?(),
        do:
          raise(ArgumentError, "global_config sets the node's environment; it needs async: false")

      saved =
        for {key, value} <- entries do
          previous = Axonn.Config.fetch_env(app, key)
          Application.put_env(app, key, value)
          {app, key, previous}
        end

      ExUnit.Callbacks.on_exit(fn -> saved |> Enum.reverse() |> Enum.each(&restore/1) end)
    end

    defp global(%{global_config: entries} = tags) when entries != [] do
      if tags[:async],
        do:
          raise(
            ArgumentError,
            "global_config: sets the node's environment; it needs async: false"
          )

      for {app, pairs} <- entries, do: global_config(app, pairs)
    end

    defp global(_tags), do: :ok

    defp async? do
      with {module, _test} <- Process.get(:"$process_label"),
           true <- function_exported?(module, :__ex_unit__, 1) do
        module.__ex_unit__(:config).async?
      else
        _ -> false
      end
    end

    defp restore({app, key, {:ok, value}}), do: Application.put_env(app, key, value)
    defp restore({app, key, :error}), do: Application.delete_env(app, key)

    defp events(nil), do: []
    defp events([first | _] = event) when is_atom(first), do: [event]
    defp events(events) when is_list(events), do: events

    defp attach(event, test, tags) do
      id = {__MODULE__, test, event}

      :ok =
        :telemetry.attach(id, event, &__MODULE__.handle_event/4, %{
          test: test,
          async?: tags[:async] != false
        })

      id
    end

    defp tmp_dir(%{tmp_dir: dir}) when is_binary(dir), do: dir
    defp tmp_dir(_tags), do: nil

    defp watch(test, handlers, dir) do
      spawn(fn ->
        ref = Process.monitor(test)

        receive do
          {:DOWN, ^ref, :process, ^test, _reason} ->
            Enum.each(handlers, &:telemetry.detach/1)
            if dir, do: File.rm_rf(dir)
        end
      end)
    end

    defp reach do
      [self() | Process.get(:"$callers", [])]
      |> Enum.concat(Enum.filter(Process.get(:"$ancestors", []), &is_pid/1))
      |> Enum.concat(List.wrap(Axonn.Owner.owner_of(self())))
    end
  end
end
