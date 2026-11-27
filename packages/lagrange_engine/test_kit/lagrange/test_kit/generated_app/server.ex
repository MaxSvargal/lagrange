if Mix.env() == :test and Code.ensure_loaded?(LagrangeTestKit.Owner) do
  defmodule Lagrange.TestKit.GeneratedApp.Server do
    @moduledoc """
    A generated app served on its test port, registered under the test that
    started it and stopped with its OS process, database and tree when that
    test ends (`testing/FR-037`).
    """
    @moduledoc tier: :internal

    use GenServer

    alias Lagrange.TestKit.GeneratedApp

    @poll 500

    @doc false
    def start_link(opts), do: GenServer.start_link(__MODULE__, opts)

    @doc false
    def await!(server, timeout) do
      case GenServer.call(server, :await, timeout) do
        {:ok, app} ->
          app

        {:error, output} ->
          raise "the generated app did not start:\n\n" <> GeneratedApp.tail(output)
      end
    end

    @doc false
    def drain(owner) do
      for pid <- LagrangeTestKit.Owner.members(owner), server?(pid) do
        GenServer.stop(pid, :shutdown, :timer.minutes(2))
      end

      :ok
    end

    defp server?(pid) do
      case Process.info(pid, :dictionary) do
        {:dictionary, dictionary} -> dictionary[:"$initial_call"] == {__MODULE__, :init, 1}
        nil -> false
      end
    end

    @impl true
    def init(opts) do
      Process.flag(:trap_exit, true)
      :ok = Lagrange.Owner.adopt(Keyword.fetch!(opts, :carried), drain: __MODULE__)

      state = %{
        id: Ash.UUID.generate(),
        root: GeneratedApp.tmp("generated-app"),
        port: Keyword.fetch!(opts, :port),
        files: Keyword.fetch!(opts, :files),
        server: nil,
        os_pid: nil,
        output: "",
        result: nil,
        waiting: []
      }

      {:ok, state, {:continue, :boot}}
    end

    @impl true
    def handle_continue(:boot, state) do
      glue = GeneratedApp.glue()
      store_env = glue.open_store(state.id)
      root = state.root
      :ok = GeneratedApp.write_tree(state.files, root)
      glue.pin(root)
      :ok = GeneratedApp.with_locked_deps(root)
      GeneratedApp.with_umbrella_versions(root)

      with {_out, 0, deps_env} <- GeneratedApp.dependencies!(root),
           env = [{"MIX_ENV", "test"} | deps_env] ++ store_env,
           :ok <- prepare(root, env) do
        {:noreply, serve(state, env)}
      else
        {output, _status, _env} -> {:noreply, settle(state, {:error, output})}
        {:error, output} -> {:noreply, settle(state, {:error, output})}
      end
    end

    defp prepare(root, env) do
      if File.exists?(Path.join([root, "lib", GeneratedApp.app(), "repo.ex"])) do
        repo = Macro.camelize(GeneratedApp.app()) <> ".Repo"

        migrate =
          ~s|mix run --no-deps-check -e 'Ecto.Migrator.run(#{repo}, :up, all: true, log: false)'|

        with {_out, 0} <- GeneratedApp.codegen(root, env),
             {_out, 0} <- GeneratedApp.shell(root, env, migrate) do
          :ok
        else
          {output, _status} -> {:error, output}
        end
      else
        :ok
      end
    end

    defp serve(state, env) do
      server =
        Port.open({:spawn_executable, System.find_executable("sh")}, [
          :binary,
          :exit_status,
          :stderr_to_stdout,
          cd: state.root,
          env:
            Enum.map(env, fn {k, v} ->
              {String.to_charlist(k), if(v, do: String.to_charlist(v), else: false)}
            end),
          args: ["-c", "exec mix run --no-deps-check --no-start --no-halt -e '" <> boot() <> "'"]
        ])

      {:os_pid, os_pid} = Port.info(server, :os_pid)
      Process.send_after(self(), :poll, @poll)
      %{state | server: server, os_pid: os_pid}
    end

    defp boot do
      app = GeneratedApp.app()
      endpoint = Macro.camelize(app) <> "Web.Endpoint"

      "Application.put_env(:#{app}, #{endpoint}, Keyword.put(Application.get_env(:#{app}, #{endpoint}, []), :server, true)); " <>
        "{:ok, _} = Application.ensure_all_started(:#{app})"
    end

    defp url(state), do: "http://127.0.0.1:#{state.port + 1}/"

    @impl true
    def handle_call(:await, from, %{result: nil} = state),
      do: {:noreply, %{state | waiting: [from | state.waiting]}}

    def handle_call(:await, _from, state), do: {:reply, state.result, state}

    @impl true
    def handle_info(:poll, %{result: nil} = state) do
      case Req.get(url(state), retry: false, receive_timeout: 5_000) do
        {:ok, %{status: status}} when status < 500 ->
          app = %{url: url(state), server: self(), os_pid: state.os_pid, root: state.root}
          {:noreply, settle(state, {:ok, app})}

        _not_yet ->
          Process.send_after(self(), :poll, @poll)
          {:noreply, state}
      end
    end

    def handle_info(:poll, state), do: {:noreply, state}

    def handle_info({server, {:data, data}}, %{server: server} = state),
      do: {:noreply, %{state | output: GeneratedApp.tail(state.output <> data, 200)}}

    def handle_info({server, {:exit_status, status}}, %{server: server} = state) do
      output = state.output <> "\nthe generated app exited #{status}"
      {:stop, :normal, settle(%{state | server: nil, os_pid: nil}, {:error, output})}
    end

    def handle_info({:EXIT, pid, reason}, state) when is_pid(pid), do: {:stop, reason, state}

    def handle_info(_message, state), do: {:noreply, state}

    defp settle(%{result: nil} = state, result) do
      Enum.each(state.waiting, &GenServer.reply(&1, result))
      %{state | result: result, waiting: []}
    end

    defp settle(state, _result), do: state

    @impl true
    def terminate(_reason, state) do
      stop_os(state.server, state.os_pid)
      GeneratedApp.glue().close_store(state.id)
      remove(state.root)
      :ok
    end

    defp stop_os(nil, _os_pid), do: :ok

    defp stop_os(port, os_pid) do
      signal(os_pid, "TERM")

      unless exited?(port, 10_000) do
        signal(os_pid, "KILL")
        exited?(port, 5_000)
      end

      safe_close(port)
    end

    defp exited?(port, timeout) do
      receive do
        {^port, {:exit_status, _status}} -> true
      after
        timeout -> false
      end
    end

    defp signal(os_pid, name),
      do: System.cmd("kill", ["-" <> name, to_string(os_pid)], stderr_to_stdout: true)

    defp safe_close(port) do
      Port.close(port)
    rescue
      ArgumentError -> :ok
    end

    defp remove(root) do
      trash = root <> "-removed"

      case File.rename(root, trash) do
        :ok -> System.cmd("sh", ["-c", "rm -rf \"$1\" > /dev/null 2>&1 &", "sh", trash])
        {:error, _reason} -> File.rm_rf(root)
      end
    end
  end
end
