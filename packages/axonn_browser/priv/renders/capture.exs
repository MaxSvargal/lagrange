# Captures one LiveView page once its socket has connected (`design/FR-327`),
# over the DevTools protocol of the browser named by `BROWSER`.
#
#     elixir capture.exs URL PNG WIDTH HEIGHT REDUCED_MOTION WAIT_MS
#
# Writes the PNG and, beside it, `PNG.console` with the page's console lines.
# A socket that never connects within WAIT_MS still yields a capture, and the
# console file names it.

defmodule Capture.Socket do
  def connect(url) do
    %URI{host: host, port: port, path: path} = URI.parse(url)

    {:ok, socket} =
      :gen_tcp.connect(String.to_charlist(host), port, [:binary, active: false, packet: :raw])

    key = Base.encode64(:crypto.strong_rand_bytes(16))

    :ok =
      :gen_tcp.send(socket, [
        "GET #{path} HTTP/1.1\r\nHost: #{host}:#{port}\r\nUpgrade: websocket\r\n",
        "Connection: Upgrade\r\nSec-WebSocket-Key: #{key}\r\nSec-WebSocket-Version: 13\r\n\r\n"
      ])

    {"HTTP/1.1 101" <> _rest, buffer} = headers(socket, "")
    Process.put(:buffer, buffer)
    socket
  end

  defp headers(socket, acc) do
    case :binary.split(acc, "\r\n\r\n") do
      [head, rest] ->
        {head, rest}

      [_partial] ->
        {:ok, more} = :gen_tcp.recv(socket, 0, 10_000)
        headers(socket, acc <> more)
    end
  end

  def send_text(socket, text) do
    text = IO.iodata_to_binary(text)
    mask = :crypto.strong_rand_bytes(4)
    size = byte_size(text)

    length =
      cond do
        size < 126 -> <<1::1, size::7>>
        size < 65_536 -> <<1::1, 126::7, size::16>>
        true -> <<1::1, 127::7, size::64>>
      end

    masked = :crypto.exor(text, binary_part(:binary.copy(mask, div(size, 4) + 1), 0, size))
    :ok = :gen_tcp.send(socket, [<<1::1, 0::3, 1::4>>, length, mask, masked])
  end

  def recv(socket, timeout), do: recv(socket, timeout, "")

  defp recv(socket, timeout, acc) do
    <<fin::1, _rsv::3, opcode::4, _masked::1, size::7>> = take(socket, 2, timeout)

    size =
      case size do
        126 -> with <<n::16>> <- take(socket, 2, timeout), do: n
        127 -> with <<n::64>> <- take(socket, 8, timeout), do: n
        n -> n
      end

    payload = take(socket, size, timeout)

    case {opcode, fin} do
      {9, _fin} -> recv(socket, timeout, acc)
      {8, _fin} -> exit(:closed)
      {_text, 1} -> acc <> payload
      {_text, 0} -> recv(socket, timeout, acc <> payload)
    end
  end

  defp take(socket, n, timeout) do
    case Process.get(:buffer) do
      <<bytes::binary-size(^n), rest::binary>> ->
        Process.put(:buffer, rest)
        bytes

      buffer ->
        case :gen_tcp.recv(socket, 0, timeout) do
          {:ok, more} ->
            Process.put(:buffer, buffer <> more)
            take(socket, n, timeout)
          {:error, reason} -> exit(reason)
        end
    end
  end
end

defmodule Capture do
  @connected """
  (() => {
    const views = document.querySelectorAll("[data-phx-session]");
    return views.length === 0 || [...views].every((view) => view.classList.contains("phx-connected"));
  })()
  """

  def main([url, png, width, height, reduced, wait]) do
    browser = System.fetch_env!("BROWSER")
    profile = Path.join(System.tmp_dir!(), "axonn-capture-#{System.unique_integer([:positive])}")

    port =
      Port.open({:spawn_executable, browser}, [
        :binary,
        :stderr_to_stdout,
        args: [
          "--headless",
          "--no-sandbox",
          "--disable-gpu",
          "--hide-scrollbars",
          "--remote-debugging-port=0",
          "--user-data-dir=#{profile}",
          "about:blank"
        ]
      ])

    try do
      conn = Capture.Socket.connect(devtools(port, ""))
      Process.put(:console, [])
      Process.put(:next, 0)

      %{"targetId" => target} = call(conn, nil, "Target.createTarget", %{url: "about:blank"})

      %{"sessionId" => session} =
        call(conn, nil, "Target.attachToTarget", %{targetId: target, flatten: true})

      for method <- ~w(Page.enable Runtime.enable Log.enable), do: call(conn, session, method, %{})

      call(conn, session, "Emulation.setDeviceMetricsOverride", %{
        width: String.to_integer(width),
        height: String.to_integer(height),
        deviceScaleFactor: 1,
        mobile: false
      })

      if reduced == "1" do
        call(conn, session, "Emulation.setEmulatedMedia", %{
          features: [%{name: "prefers-reduced-motion", value: "reduce"}]
        })
      end

      call(conn, session, "Page.navigate", %{url: url})
      deadline = System.monotonic_time(:millisecond) + String.to_integer(wait)
      await_event(conn, "Page.loadEventFired", deadline)

      unless connected?(conn, session, deadline) do
        note(
          "the LiveView socket did not connect within #{wait} ms; this capture is the page before it connected"
        )
      end

      evaluate(conn, session, "new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done)))")
      %{"data" => data} = call(conn, session, "Page.captureScreenshot", %{format: "png"})
      File.write!(png, Base.decode64!(data))
    after
      File.write!(png <> ".console", Enum.join(Enum.reverse(Process.get(:console, [])), "\n"))
      stop(port)
      File.rm_rf(profile)
    end
  end

  defp devtools(port, seen) do
    receive do
      {^port, {:data, data}} ->
        seen = seen <> data

        case Regex.run(~r{DevTools listening on (ws://\S+)}, seen) do
          [_line, url] -> url
          nil -> devtools(port, seen)
        end
    after
      15_000 -> exit(:no_devtools)
    end
  end

  defp connected?(conn, session, deadline) do
    cond do
      evaluate(conn, session, @connected) == true -> true
      System.monotonic_time(:millisecond) >= deadline -> false
      true -> Process.sleep(100) == :ok and connected?(conn, session, deadline)
    end
  end

  defp evaluate(conn, session, expression) do
    case call(conn, session, "Runtime.evaluate", %{
           expression: expression,
           awaitPromise: true,
           returnByValue: true
         }) do
      %{"result" => %{"value" => value}} -> value
      _undefined -> nil
    end
  end

  defp call(conn, session, method, params) do
    id = Process.get(:next) + 1
    Process.put(:next, id)
    message = %{id: id, method: method, params: params}
    message = if session, do: Map.put(message, :sessionId, session), else: message
    Capture.Socket.send_text(conn, :json.encode(message))
    reply(conn, id)
  end

  defp reply(conn, id) do
    text = Capture.Socket.recv(conn, 15_000)

    case :json.decode(text) do
      %{"id" => ^id, "result" => result} -> result
      %{"id" => ^id, "error" => error} -> exit({:devtools, error})
      event ->
        heard(event)
        reply(conn, id)
    end
  end

  defp await_event(conn, method, deadline) do
    timeout = max(deadline - System.monotonic_time(:millisecond), 1)

    case :json.decode(Capture.Socket.recv(conn, timeout)) do
      %{"method" => ^method} -> :ok
      event ->
        heard(event)
        await_event(conn, method, deadline)
    end
  catch
    :exit, :timeout -> :ok
  end

  defp heard(%{"method" => "Runtime.consoleAPICalled", "params" => params}) do
    text = Enum.map_join(params["args"] || [], " ", &(&1["value"] || &1["description"] || ""))
    note("CONSOLE(#{params["type"]}): #{text}")
  end

  defp heard(%{"method" => "Runtime.exceptionThrown", "params" => %{"exceptionDetails" => details}}) do
    note("Uncaught " <> ((details["exception"] || %{})["description"] || details["text"] || ""))
  end

  defp heard(%{"method" => "Log.entryAdded", "params" => %{"entry" => entry}}) do
    note("CONSOLE(#{entry["level"]}): #{entry["text"]}")
  end

  defp heard(_event), do: :ok

  defp note(line), do: Process.put(:console, [line | Process.get(:console, [])])

  defp stop(port) do
    case Port.info(port, :os_pid) do
      {:os_pid, pid} -> System.cmd("kill", [to_string(pid)], stderr_to_stdout: true)
      nil -> :ok
    end

    Port.close(port)
  catch
    _kind, _reason -> :ok
  end
end

Capture.main(System.argv())
