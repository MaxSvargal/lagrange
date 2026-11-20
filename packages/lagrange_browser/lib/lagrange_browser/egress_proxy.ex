defmodule LagrangeBrowser.EgressProxy do
  @moduledoc """
  A sandboxed client's one way out: the designer CLI's, through
  `HTTPS_PROXY` on 127.0.0.1, and a capture browser's, through
  `priv/template-recorder/relay.mjs` on a Unix socket that belongs to one
  capture.

  Every request, redirect hops included, is a new request here. It is
  decided by `LagrangeSite.Address.resolve/2` under the caller's `:destination`
  and dialled at the **resolved address**, never the name, so DNS rebinding
  dials the checked answer. A refused class is answered `403` with
  `x-lagrange-refused: <class>`, undialled.

  ## Both proxy forms

  * `CONNECT host:port`: answered `200` and spliced. HTTPS stays end to end;
    the proxy sees only the name.
  * `GET http://host/...`: absolute form. One request per client
    connection: the request is forwarded with `connection: close`, the
    response's head is rewritten to say `connection: close`, and bytes the
    client sends past the request's body are dropped. A client that would
    keep the connection alive for a second request, to any host, opens a new
    one instead and meets the check again.

  ⚠️ No client-side read timeout: a model's event stream runs one way for
  minutes, and a timeout on the silent direction would cut it short.

  ## Options

  * `:label`: names the caller in the refusal log (`"designer"`, `"capture"`).
  * `:destination`: the module `LagrangeSite.Address` decides with. Without it
    every request is refused.
  * `:path`: the Unix socket to listen on, replacing a stale socket file
    there. Without it the proxy listens on 127.0.0.1 at a free port.
  * `:name`: the name the proxy's supervisor registers under.
  * `:resolver`: passed to `LagrangeSite.Address.resolve/2`.
  * `:connect`: `(address, port) -> {:ok, :gen_tcp.socket()} | {:error, term}`,
    default `:gen_tcp.connect/4` with an active binary socket.
  * `:pin`: `{{name, port}, {address, upstream_port}}`. The proxy answers only
    `name:port`, for `CONNECT` and absolute-form requests alike, and dials
    `address:upstream_port` with `:connect`, without `LagrangeSite.Address`.
    Every other destination is refused before anything is dialled
    (`agents/FR-232`).
  * `:tools`: `(method, token, body) -> {status, answer | nil}`. Given, a
    request for `/mcp/<token>` on the proxy's own port is answered by it
    before the address check, which would refuse it as loopback.
  """
  @moduledoc tier: :public

  @doc false
  def child_spec(opts) do
    %{
      id: {__MODULE__, Keyword.get(opts, :path, Keyword.get(opts, :name))},
      start: {__MODULE__, :start_link, [opts]},
      type: :supervisor,
      restart: if(Keyword.has_key?(opts, :path), do: :temporary, else: :permanent)
    }
  end

  @doc "Starts the proxy on `opts[:path]`, or on 127.0.0.1 without one."
  @spec start_link(keyword()) :: Supervisor.on_start()
  def start_link(opts \\ []) do
    path = Keyword.get(opts, :path)
    if path, do: _ = File.rm(path)

    supervisor =
      case Keyword.fetch(opts, :name) do
        {:ok, name} -> [supervisor_options: [name: name]]
        :error -> []
      end

    with {:ok, pid} <-
           ThousandIsland.start_link(
             [
               port: 0,
               handler_module: __MODULE__.Handler,
               handler_options:
                 Keyword.take(opts, [:label, :destination, :resolver, :connect, :tools, :pin]),
               transport_options: transport(path),
               read_timeout: :infinity
             ] ++ supervisor
           ) do
      # The sandbox's user is not this process's (the image runs as `pwuser`).
      if path, do: File.chmod!(path, 0o777)
      {:ok, pid}
    end
  end

  defp transport(nil), do: [ip: {127, 0, 0, 1}]
  defp transport(path), do: [ifaddr: {:local, path}]

  @doc "Stops the proxy and removes its socket file."
  @spec stop(pid(), String.t() | nil) :: :ok
  def stop(pid, path \\ nil) do
    try do
      if Process.alive?(pid), do: ThousandIsland.stop(pid)
    catch
      # Already stopping with its linked owner.
      :exit, _reason -> :ok
    end

    if path, do: _ = File.rm(path)
    :ok
  end
end

defmodule LagrangeBrowser.EgressProxy.Handler do
  @moduledoc false
  use ThousandIsland.Handler

  require Logger

  alias LagrangeSite.Address

  # A request line and headers. A client that sends more before its blank
  # line is not a proxy client.
  @max_head 16_384
  # A response head longer than this is passed on unrewritten.
  @max_response_head 65_536
  # A JSON-RPC request from the designer's MCP client: a tool's arguments, which
  # are a query or a path. Nothing legitimate comes near this.
  @max_tools_body 1_000_000
  @dial_timeout 10_000

  @impl ThousandIsland.Handler
  def handle_connection(_socket, opts) do
    {:continue,
     %{head: "", upstream: nil, opts: opts, mode: nil, remaining: 0, response: {:head, ""}}}
  end

  @impl ThousandIsland.Handler
  def handle_data(data, socket, %{tools: {method, token, length, body}} = state) do
    tools(method, token, length, body <> data, socket, state)
  end

  def handle_data(data, socket, %{upstream: nil} = state) do
    head = state.head <> data

    case :binary.split(head, "\r\n\r\n") do
      [request, rest] -> route(request, rest, socket, state)
      [_partial] when byte_size(head) > @max_head -> refuse(socket, 431, :head_too_large)
      [_partial] -> {:continue, %{state | head: head}}
    end
  end

  def handle_data(data, _socket, %{mode: :tunnel} = state),
    do: forward(data, state.upstream, state)

  # The rest of the one request's body; anything past it is a second request
  # this connection does not carry.
  def handle_data(data, _socket, state) do
    {body, state} = body(data, state)
    forward(body, state.upstream, state)
  end

  @impl GenServer
  def handle_info({:tcp, upstream, data}, {socket, %{upstream: upstream} = state}) do
    {out, state} = response(data, state)

    case send_out(socket, out) do
      :ok -> {:noreply, {socket, state}, socket.read_timeout}
      {:error, _} -> {:stop, :normal, {socket, state}}
    end
  end

  def handle_info({:tcp_closed, upstream}, {socket, %{upstream: upstream} = state}) do
    {:stop, :normal, {socket, state}}
  end

  def handle_info({:tcp_error, upstream, _reason}, {socket, %{upstream: upstream} = state}) do
    {:stop, :normal, {socket, state}}
  end

  @impl ThousandIsland.Handler
  def handle_close(_socket, %{upstream: upstream}) when is_port(upstream),
    do: :gen_tcp.close(upstream)

  def handle_close(_socket, _state), do: :ok

  # ⚠️ The caller's own tools (`/mcp/...` on this very port) are answered before the
  # address check, which would refuse them as loopback; every other
  # loopback target still meets `Address.resolve/2`'s refusal.
  defp route(request, rest, socket, state) do
    case tools_target(request, socket, state.opts) do
      {:ok, method, token} ->
        tools(method, token, content_length(request), rest, socket, state)

      :error ->
        open(request, rest, socket, state)
    end
  end

  defp tools_target(request, socket, opts) do
    with true <- Keyword.has_key?(opts, :tools),
         [method, target, "HTTP/" <> _] <-
           request |> String.split("\r\n", parts: 2) |> hd() |> String.split(" "),
         {:ok, {_ip, own_port}} <- ThousandIsland.Socket.sockname(socket),
         {:ok, "/mcp/" <> token} <- own_path(target, own_port),
         true <- token != "" and not String.contains?(token, "/") do
      {:ok, method, token}
    else
      _ -> :error
    end
  end

  # Absolute form, which is how the CLI's MCP client asks through a proxy, and
  # origin form, which is how it would ask were loopback ever exempted.
  defp own_path("/" <> _ = path, _own_port), do: {:ok, path}

  defp own_path("http://" <> _ = url, own_port) do
    case URI.parse(url) do
      %URI{host: host, port: ^own_port, path: path} when host in ["127.0.0.1", "localhost"] ->
        {:ok, path}

      _other ->
        :error
    end
  end

  defp own_path(_target, _own_port), do: :error

  defp content_length(request) do
    request
    |> String.split("\r\n")
    |> Enum.find_value(0, fn line ->
      case String.split(line, ":", parts: 2) do
        [name, value] ->
          if String.downcase(name) == "content-length",
            do: value |> String.trim() |> Integer.parse() |> elem(0)

        _ ->
          nil
      end
    end)
  end

  defp tools(_method, _token, length, _body, socket, _state) when length > @max_tools_body,
    do: refuse(socket, 413, :tools_body_too_large)

  defp tools(method, token, length, body, _socket, state) when byte_size(body) < length,
    do: {:continue, Map.put(state, :tools, {method, token, length, body})}

  defp tools(method, token, length, body, socket, state) do
    answer_tools = Keyword.fetch!(state.opts, :tools)
    {status, answer} = answer_tools.(method, token, binary_part(body, 0, length))

    head =
      "HTTP/1.1 #{status} #{phrase(status)}\r\nconnection: close\r\n" <>
        if(answer,
          do: "content-type: application/json\r\ncontent-length: #{byte_size(answer)}\r\n\r\n",
          else: "content-length: 0\r\n\r\n"
        )

    ThousandIsland.Socket.send(socket, head <> (answer || ""))
    {:close, %{upstream: nil}}
  end

  defp open(request, rest, socket, state) do
    case dial_target(request, state.opts) do
      {:ok, method, upstream} -> splice(method, request, rest, upstream, socket, state)
      {:refused, status, reason} -> refuse(socket, status, reason)
    end
  end

  defp dial_target(request, opts) do
    label = Keyword.get(opts, :label, "egress")

    with {:ok, method, url} <- target(request),
         {:ok, destination} <- destination(url, opts),
         {:ok, upstream} <- dial(destination, opts) do
      {:ok, method, upstream}
    else
      {:error, :bad_request} ->
        {:refused, 400, :bad_request}

      {:error, %{kind: :address_refused, class: class} = refusal} ->
        Logger.warning(
          "#{label} egress refused #{refusal[:host]} (#{refusal[:address]}): class #{class}"
        )

        {:refused, 403, class}

      {:error, %{kind: kind} = refusal} ->
        Logger.warning("#{label} egress refused: #{kind} #{inspect(Map.delete(refusal, :kind))}")
        {:refused, 403, kind}

      {:error, {:dial, reason}} ->
        {:refused, 502, reason}

      {:error, :not_the_application} ->
        {:refused, 403, :not_the_application}
    end
  end

  defp destination(url, opts) do
    case Keyword.fetch(opts, :pin) do
      {:ok, {{name, port}, {address, upstream_port}}} ->
        case URI.parse(url) do
          %URI{host: host, port: ^port} when is_binary(host) ->
            if String.downcase(host) == String.downcase(name),
              do: {:ok, %{address: address, port: upstream_port}},
              else: {:error, :not_the_application}

          _other ->
            {:error, :not_the_application}
        end

      :error ->
        Address.resolve(url, Keyword.take(opts, [:resolver, :destination]))
    end
  end

  # `CONNECT host:port` becomes the URL `Address` reads, so its port rule (80
  # and 443 only) holds for tunnels too.
  defp target(request) do
    case request |> String.split("\r\n", parts: 2) |> hd() |> String.split(" ") do
      ["CONNECT", authority, "HTTP/" <> _] ->
        scheme = if String.ends_with?(authority, ":80"), do: "http", else: "https"
        {:ok, :connect, "#{scheme}://#{authority}"}

      [method, "http://" <> _ = url, "HTTP/" <> _] ->
        {:ok, method, url}

      _other ->
        {:error, :bad_request}
    end
  end

  defp dial(%{address: address, port: port}, opts) do
    connect = Keyword.get(opts, :connect, &default_connect/2)

    case connect.(address, port) do
      {:ok, upstream} -> {:ok, upstream}
      {:error, reason} -> {:error, {:dial, reason}}
    end
  end

  defp default_connect(address, port),
    do: :gen_tcp.connect(address, port, [:binary, active: true], @dial_timeout)

  defp splice(:connect, _request, rest, upstream, socket, state) do
    state = %{state | head: "", upstream: upstream, mode: :tunnel}

    case ThousandIsland.Socket.send(socket, "HTTP/1.1 200 Connection established\r\n\r\n") do
      :ok -> forward(rest, upstream, state)
      {:error, _reason} -> {:close, state}
    end
  end

  defp splice(_method, request, rest, upstream, _socket, state) do
    state = %{state | head: "", upstream: upstream, mode: :http, remaining: body_length(request)}
    {body, state} = body(rest, state)
    forward(close_after(request) <> "\r\n\r\n" <> body, upstream, state)
  end

  defp forward("", _upstream, state), do: {:continue, state}

  defp forward(bytes, upstream, state) do
    case :gen_tcp.send(upstream, bytes) do
      :ok -> {:continue, state}
      {:error, _} -> {:close, state}
    end
  end

  defp refuse(socket, status, reason) do
    ThousandIsland.Socket.send(
      socket,
      "HTTP/1.1 #{status} #{phrase(status)}\r\ncontent-length: 0\r\n" <>
        "x-lagrange-refused: #{reason}\r\nconnection: close\r\n\r\n"
    )

    {:close, %{upstream: nil}}
  end

  defp phrase(200), do: "OK"
  defp phrase(202), do: "Accepted"
  defp phrase(400), do: "Bad Request"
  defp phrase(403), do: "Forbidden"
  defp phrase(404), do: "Not Found"
  defp phrase(405), do: "Method Not Allowed"
  defp phrase(413), do: "Content Too Large"
  defp phrase(431), do: "Request Header Fields Too Large"
  defp phrase(502), do: "Bad Gateway"
  defp phrase(status), do: Integer.to_string(status)

  # One request per connection, both ways: the connection headers are dropped
  # and `connection: close` is added.
  defp close_after(head) do
    [line | headers] = String.split(head, "\r\n")
    Enum.join([line | Enum.reject(headers, &hop_header?/1)] ++ ["connection: close"], "\r\n")
  end

  defp hop_header?(header) do
    header_name(header) in ["connection", "proxy-connection", "keep-alive"]
  end

  defp header_name(header), do: header |> String.split(":", parts: 2) |> hd() |> String.downcase()

  # How much of what follows the request head is its body: `content-length`,
  # the rest of the stream when chunked, else nothing.
  defp body_length(request) do
    headers = request |> String.split("\r\n") |> tl()

    length =
      Enum.find_value(headers, fn header ->
        case String.split(header, ":", parts: 2) do
          [name, value] ->
            if String.downcase(name) == "content-length", do: Integer.parse(String.trim(value))

          _other ->
            nil
        end
      end)

    cond do
      Enum.any?(headers, &(header_name(&1) == "transfer-encoding")) -> :stream
      match?({n, ""} when n >= 0, length) -> elem(length, 0)
      true -> 0
    end
  end

  defp body(data, %{remaining: :stream} = state), do: {data, state}

  defp body(data, %{remaining: remaining} = state) when byte_size(data) <= remaining,
    do: {data, %{state | remaining: remaining - byte_size(data)}}

  defp body(data, %{remaining: remaining} = state),
    do: {binary_part(data, 0, remaining), %{state | remaining: 0}}

  # The response's head is rewritten to close the connection after it, so
  # the client does not send a second request down this one.
  defp response(data, %{mode: :http, response: {:head, buffered}} = state) do
    buffered = buffered <> data

    case :binary.split(buffered, "\r\n\r\n") do
      [head, rest] ->
        {close_after(head) <> "\r\n\r\n" <> rest, %{state | response: :body}}

      [_partial] when byte_size(buffered) > @max_response_head ->
        {buffered, %{state | response: :body}}

      [_partial] ->
        {"", %{state | response: {:head, buffered}}}
    end
  end

  defp response(data, state), do: {data, state}

  defp send_out(_socket, ""), do: :ok
  defp send_out(socket, data), do: ThousandIsland.Socket.send(socket, data)
end
