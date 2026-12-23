defmodule Lagrange.ModelAccess.Cli.Servers.Owner do
  @moduledoc """
  The process that owns one declared MCP server for one invocation
  (`model-access/FR-074`): it starts the server under the confinement its
  module declares, speaks JSON-RPC to it a line at a time over stdin and
  stdout, keeps its stderr up to a bound, and stops it when the invocation
  ends or its caller dies.

  A call that times out, or that the server's exit or an unreadable line
  leaves unanswered, is answered as a tool error the model reads.
  """
  @moduledoc tier: :internal
  use GenServer

  require Logger

  @stderr_bytes 65_536
  @call_timeout 600_000
  @line_bytes 4_194_304
  @kill_after_ms 1_000

  @type confined :: %{cmd: String.t(), args: [String.t()], env: list(), cd: String.t()}

  @doc """
  Starts the server `name` declares with `spec`, confined by
  `confinement`'s `confine/2`, owned by the calling process.
  `{:error, {:cannot_enforce, name, sentence}}` when the host cannot
  confine it, and nothing starts.
  """
  @spec start(String.t(), map(), module()) ::
          {:ok, pid()} | {:error, {:cannot_enforce | :not_started, String.t(), String.t()}}
  def start(name, spec, confinement) do
    stderr_dir = stderr_dir(name)

    case confinement.confine(wrapped(spec, stderr_dir), confinement_opts(spec, stderr_dir)) do
      {:ok, confined} ->
        GenServer.start(__MODULE__, {name, spec, confined, stderr_dir, self()})

      {:error, {:cannot_enforce, capability, detail}} ->
        File.rm_rf(stderr_dir)

        {:error,
         {:cannot_enforce, name,
          "This host cannot confine the #{name} tool server (#{capability}), so the step " <>
            "that needs it cannot run here. #{detail}"}}

      {:error, reason} ->
        File.rm_rf(stderr_dir)

        {:error,
         {:not_started, name, "The #{name} tool server could not start: #{inspect(reason)}."}}
    end
  end

  @doc """
  Forwards one JSON-RPC request body to the server and answers `{status,
  body}` as the MCP route does: `202` and no body for a notification.
  """
  @spec forward(pid(), binary()) :: {pos_integer(), binary() | nil}
  def forward(owner, body) do
    GenServer.call(owner, {:forward, body}, :infinity)
  catch
    :exit, _gone -> {404, nil}
  end

  @doc "Stops the server; answers its record: name, stderr kept, exit status."
  @spec stop(pid()) :: %{name: String.t(), stderr: binary(), exit: term()}
  def stop(owner) do
    GenServer.call(owner, :stop, :infinity)
  catch
    :exit, _gone -> %{name: "", stderr: "", exit: :gone}
  end

  @doc false
  @spec confinement_opts(map(), String.t()) :: keyword()
  def confinement_opts(spec, stderr_dir) do
    {permit_path, writes} =
      case Map.get(spec, :write, []) do
        [first | rest] -> {first, rest}
        [] -> {stderr_dir, []}
      end

    [
      permit_path: permit_path,
      permit_extra_subpaths: Enum.uniq(writes ++ [stderr_dir]) -- [permit_path],
      permit_read_subpaths: Map.get(spec, :read, []),
      env: Map.get(spec, :env, []),
      egress: egress(Map.get(spec, :network, :none))
    ]
  end

  defp egress({:loopback, port}) when is_integer(port), do: {:loopback_only, port}
  defp egress(_none), do: :none

  # ⚠️ stderr goes to a file the owner reads at the end: a port carries one stream.
  defp wrapped(spec, stderr_dir) do
    {"/bin/sh",
     [
       "-c",
       ~S(err="$1"; shift; exec "$@" 2>>"$err"),
       "sh",
       Path.join(stderr_dir, "stderr"),
       spec.command | Map.get(spec, :args, [])
     ]}
  end

  defp stderr_dir(name) do
    dir =
      Path.join(System.tmp_dir!(), "mcp-#{name}-#{System.pid()}-#{:rand.uniform(1_000_000_000)}")

    File.mkdir_p!(dir)
    dir
  end

  @impl GenServer
  def init({name, spec, confined, stderr_dir, caller}) do
    Process.flag(:trap_exit, true)
    Process.monitor(caller)

    port =
      Port.open({:spawn_executable, confined.cmd}, [
        :binary,
        :exit_status,
        :use_stdio,
        :hide,
        {:line, @line_bytes},
        {:args, confined.args},
        {:cd, confined.cd},
        {:env, only(Map.get(spec, :env, []))}
      ])

    {:ok,
     %{
       name: name,
       port: port,
       os_pid: port |> Port.info(:os_pid) |> elem(1),
       timeout: Map.get(spec, :timeout, @call_timeout),
       bound: spec |> Map.get(:limits, %{}) |> Map.get(:stderr_bytes, @stderr_bytes),
       stderr_dir: stderr_dir,
       pending: %{},
       partial: "",
       protocol: [],
       exit: nil
     }}
  end

  # ⚠️ A port inherits the VM's environment; each inherited name is unset so
  # the server holds only what its module declares, and no platform credential.
  defp only(declared) do
    names = Enum.map(declared, fn {name, _value} -> to_string(name) end)

    inherited =
      for {name, _value} <- System.get_env(),
          name not in names,
          do: {String.to_charlist(name), false}

    inherited ++
      for {name, value} <- declared,
          do: {String.to_charlist(to_string(name)), String.to_charlist(to_string(value))}
  end

  @impl GenServer
  def handle_call({:forward, body}, from, state) do
    case Jason.decode(body) do
      {:ok, %{"id" => id} = request} ->
        if state.exit do
          {:reply, failed(request, "the #{state.name} tool server has stopped"), state}
        else
          send_line(state.port, request)
          timer = Process.send_after(self(), {:timeout, id}, state.timeout)
          {:noreply, put_in(state.pending[id], {from, request, timer})}
        end

      {:ok, %{"method" => _notification} = request} ->
        unless state.exit, do: send_line(state.port, request)
        {:reply, {202, nil}, state}

      _unreadable ->
        {:reply, {400, nil}, state}
    end
  end

  def handle_call(:stop, _from, state) do
    state = close(state, "the invocation ended")
    {:stop, :normal, record(state), state}
  end

  @impl GenServer
  def handle_info({port, {:data, {:noeol, chunk}}}, %{port: port} = state),
    do: {:noreply, %{state | partial: state.partial <> chunk}}

  def handle_info({port, {:data, {:eol, chunk}}}, %{port: port} = state) do
    line = state.partial <> chunk
    {:noreply, answer(Jason.decode(line), line, %{state | partial: ""})}
  end

  def handle_info({port, {:exit_status, status}}, %{port: port} = state) do
    state =
      fail_pending(%{state | exit: status}, "the #{state.name} tool server exited (#{status})")

    {:noreply, state}
  end

  def handle_info({:timeout, id}, state) do
    case Map.pop(state.pending, id) do
      {nil, _pending} ->
        {:noreply, state}

      {{from, request, _timer}, pending} ->
        GenServer.reply(
          from,
          failed(
            request,
            "the #{state.name} tool server did not answer within #{state.timeout} ms"
          )
        )

        {:noreply, %{state | pending: pending}}
    end
  end

  def handle_info({:DOWN, _ref, :process, _caller, _reason}, state) do
    state = close(state, "the invocation ended")
    {:stop, :normal, state}
  end

  def handle_info({:EXIT, _from, _reason}, state), do: {:noreply, state}

  @impl GenServer
  def terminate(_reason, state) do
    _ = close(state, "the invocation ended")
    File.rm_rf(state.stderr_dir)
    :ok
  end

  defp answer({:ok, %{"id" => id} = reply}, _line, state) when not is_map_key(reply, "method") do
    case Map.pop(state.pending, id) do
      {nil, _pending} ->
        state

      {{from, _request, timer}, pending} ->
        Process.cancel_timer(timer)
        GenServer.reply(from, {200, Jason.encode!(reply)})
        %{state | pending: pending}
    end
  end

  defp answer({:ok, _server_request}, _line, state), do: state

  # ⚠️ A line that is not JSON is a protocol error: open calls fail, the line is kept.
  defp answer({:error, _}, line, state) do
    state = %{state | protocol: [line | state.protocol]}
    fail_pending(state, "the #{state.name} tool server wrote a line that is not JSON-RPC")
  end

  defp fail_pending(state, why) do
    for {_id, {from, request, timer}} <- state.pending do
      Process.cancel_timer(timer)
      GenServer.reply(from, failed(request, why))
    end

    %{state | pending: %{}}
  end

  # ⚠️ A tool's failure is a result (`isError`), never a JSON-RPC error: the CLI
  # reads an error as a broken server and drops its tools for the turn.
  defp failed(%{"id" => id, "method" => "tools/call"}, why) do
    {200,
     Jason.encode!(%{
       "jsonrpc" => "2.0",
       "id" => id,
       "result" => %{"content" => [%{"type" => "text", "text" => why}], "isError" => true}
     })}
  end

  defp failed(%{"id" => id}, why) do
    {200,
     Jason.encode!(%{
       "jsonrpc" => "2.0",
       "id" => id,
       "error" => %{"code" => -32_603, "message" => why}
     })}
  end

  defp send_line(port, request), do: Port.command(port, [Jason.encode!(request), "\n"])

  defp close(%{exit: nil, port: port} = state, why) do
    state = fail_pending(state, "the #{state.name} tool server stopped: #{why}")
    stop_process(port, state.os_pid)
    %{state | exit: :stopped}
  end

  defp close(state, why), do: fail_pending(state, "the #{state.name} tool server stopped: #{why}")

  # ⚠️ The port stays open until the process is gone: until its exit status
  # arrives the OS process is unreaped, so its pid cannot name another process.
  defp stop_process(port, nil), do: close_port(port)

  defp stop_process(port, os_pid) do
    signal("TERM", os_pid)

    receive do
      {^port, {:exit_status, _status}} -> :ok
    after
      @kill_after_ms -> signal("KILL", os_pid)
    end

    close_port(port)
  end

  defp signal(name, os_pid),
    do: System.cmd("kill", ["-#{name}", to_string(os_pid)], stderr_to_stdout: true)

  defp close_port(port) do
    Port.close(port)
  rescue
    ArgumentError -> :ok
  end

  defp record(state) do
    stderr =
      case File.read(Path.join(state.stderr_dir, "stderr")) do
        {:ok, text} -> text
        {:error, _} -> ""
      end

    protocol = state.protocol |> Enum.reverse() |> Enum.map_join(&(&1 <> "\n"))
    kept = binary_part(stderr <> protocol, 0, min(byte_size(stderr <> protocol), state.bound))
    if kept != "", do: Logger.info("#{state.name} tool server stderr: #{kept}")
    %{name: state.name, stderr: kept, exit: state.exit}
  end
end
