defmodule LagrangeBrowser.EgressProxyTest do
  @moduledoc """
  `LagrangeBrowser.EgressProxy`: a capture browser's only
  route out refuses what its destination policy refuses, names the class, and
  dials the address it checked rather than the name.

  The resolver makes public-looking names exist, and `:connect` stands in for
  the dial: it records what it was handed and reaches a fixture on loopback.
  Each refusal is an attempt that is answered, not an absence.
  """
  use ExUnit.Case, async: true

  # a capture browser reaches the source site and no internal address
  use ExUnitProperties

  import ExUnit.CaptureLog

  alias LagrangeBrowser.EgressProxy

  @public {93, 184, 216, 34}

  setup do
    {:ok, fixture: fixture()}
  end

  # A one-page site on loopback that answers every request with its body and
  # the request line it was sent.
  defp fixture do
    {:ok, listen} = :gen_tcp.listen(0, [:binary, active: false, reuseaddr: true])
    {:ok, port} = :inet.port(listen)
    pid = spawn_link(fn -> serve(listen) end)
    :ok = :gen_tcp.controlling_process(listen, pid)
    port
  end

  defp serve(listen) do
    {:ok, client} = :gen_tcp.accept(listen)
    {:ok, request} = :gen_tcp.recv(client, 0, 5_000)
    body = "<h1>fixture</h1>\n" <> request

    :gen_tcp.send(
      client,
      "HTTP/1.1 200 OK\r\ncontent-length: #{byte_size(body)}\r\nconnection: close\r\n\r\n" <>
        body
    )

    :gen_tcp.close(client)
    serve(listen)
  end

  # Records every dial in the test process, and reaches the fixture for the
  # public address.
  defp connect_to(fixture_port, test) do
    fn address, port ->
      send(test, {:dialled, address, port})

      if address == @public,
        do: :gen_tcp.connect({127, 0, 0, 1}, fixture_port, [:binary, active: true], 2_000),
        else: {:error, :econnrefused}
    end
  end

  defp proxy(opts) do
    path = "/tmp/lagrange-egress-test-#{System.unique_integer([:positive])}.sock"

    pid =
      start_supervised!(
        {EgressProxy,
         [path: path, label: "capture", destination: LagrangeBrowser.TestPolicy] ++ opts}
      )

    on_exit(fn -> File.rm(path) end)
    {pid, path}
  end

  defp ask(path, request) do
    {:ok, socket} = :gen_tcp.connect({:local, path}, 0, [:binary, active: false], 2_000)
    :ok = :gen_tcp.send(socket, request)
    answer = recv_all(socket, "")
    :gen_tcp.close(socket)
    answer
  end

  defp recv_all(socket, acc) do
    case :gen_tcp.recv(socket, 0, 5_000) do
      {:ok, data} -> recv_all(socket, acc <> data)
      {:error, _closed} -> acc
    end
  end

  defp refused(answer) do
    case Regex.run(~r/x-lagrange-refused: (\S+)/, answer) do
      [_, class] -> class
      nil -> nil
    end
  end

  describe "the fixture site through the proxy" do
    setup %{fixture: fixture} do
      resolver = fn
        "site.example" -> {:ok, [@public]}
        _other -> {:error, :nxdomain}
      end

      {_pid, path} = proxy(resolver: resolver, connect: connect_to(fixture, self()))
      {:ok, path: path}
    end

    @tag subject: "LagrangeBrowser.EgressProxy/absolute-form-get-fetched-from"
    test "an absolute-form GET is fetched from the checked address, one request per connection",
         %{path: path} do
      answer =
        ask(
          path,
          "GET http://site.example/ HTTP/1.1\r\nhost: site.example\r\n" <>
            "proxy-connection: keep-alive\r\n\r\n"
        )

      assert answer =~ ~r{^HTTP/1\.1 200}
      assert answer =~ "<h1>fixture</h1>"
      assert answer =~ "connection: close"
      refute answer =~ "proxy-connection"
      assert_received {:dialled, @public, 80}
    end

    @tag subject: "LagrangeBrowser.EgressProxy/connect-tunnel-established-spliced"
    test "a CONNECT tunnel is established and spliced", %{path: path} do
      answer =
        ask(path, "CONNECT site.example:443 HTTP/1.1\r\n\r\nGET / HTTP/1.1\r\nhost: x\r\n\r\n")

      assert answer =~ ~r{^HTTP/1\.1 200 Connection established}
      assert answer =~ "<h1>fixture</h1>"
      assert_received {:dialled, @public, 443}
    end
  end

  describe "internal addresses are refused with their class, undialled" do
    setup %{fixture: fixture} do
      resolver = fn
        "internal.example" ->
          {:ok, [{10, 0, 0, 1}]}

        literal ->
          with {:ok, address} <- literal |> String.to_charlist() |> :inet.parse_address(),
               do: {:ok, [address]}
      end

      {_pid, path} = proxy(resolver: resolver, connect: connect_to(fixture, self()))
      {:ok, path: path}
    end

    @tag subject: "platform/FR-274/S4"
    test "a refusal names the platform and no product", %{path: path} do
      {answer, _log} =
        with_log(fn -> ask(path, "GET http://internal.example/ HTTP/1.1\r\n\r\n") end)

      assert answer =~ ~r{^x-lagrange-refused: private\r$}m
      refute answer =~ ~r/axonn/i
    end

    for {target, class} <- [
          {"127.0.0.1", "loopback"},
          {"169.254.169.254", "link_local"},
          {"internal.example", "private"}
        ] do
      @tag subject: "LagrangeBrowser.EgressProxy/refused/#{target}/#{class}"
      test "#{target} is refused as #{class}", %{path: path} do
        {answers, log} =
          with_log(fn ->
            [
              ask(path, "GET http://#{unquote(target)}/latest HTTP/1.1\r\n\r\n"),
              ask(path, "CONNECT #{unquote(target)}:443 HTTP/1.1\r\n\r\n")
            ]
          end)

        for answer <- answers do
          assert answer =~ ~r{^HTTP/1\.1 403}
          assert refused(answer) == unquote(class)
        end

        assert log =~ "class #{unquote(class)}"
        refute_received {:dialled, _, _}
      end
    end

    @tag subject: "LagrangeBrowser.EgressProxy/port-other-than-80-or"
    test "a port other than 80 or 443 is refused", %{path: path} do
      capture_log(fn ->
        assert refused(ask(path, "CONNECT internal.example:22 HTTP/1.1\r\n\r\n")) ==
                 "port_refused"
      end)
    end

    @tag subject: "LagrangeBrowser.EgressProxy/request-not-proxy-request-answered"
    test "a request that is not a proxy request is answered 400", %{path: path} do
      assert ask(path, "GET / HTTP/1.1\r\nhost: x\r\n\r\n") =~ ~r{^HTTP/1\.1 400}
    end
  end

  @tag subject: "LagrangeBrowser.EgressProxy/name-rebinds-between-lookups-dialled"
  test "a name that rebinds between lookups is dialled at the answer that was checked",
       %{fixture: fixture} do
    {:ok, lookups} = Agent.start_link(fn -> 0 end)

    # Public for the check, private for any lookup after it.
    resolver = fn "rebind.example" ->
      case Agent.get_and_update(lookups, &{&1, &1 + 1}) do
        0 -> {:ok, [@public]}
        _later -> {:ok, [{10, 0, 0, 7}]}
      end
    end

    test = self()
    dial = connect_to(fixture, test)

    # A dial handed a name instead of an address resolves it again, as
    # `:gen_tcp.connect/4` would.
    connect = fn
      address, port when is_tuple(address) ->
        dial.(address, port)

      name, port ->
        {:ok, [address | _]} = resolver.(to_string(name))
        dial.(address, port)
    end

    {_pid, path} = proxy(resolver: resolver, connect: connect)

    answer = ask(path, "GET http://rebind.example/ HTTP/1.1\r\nhost: rebind.example\r\n\r\n")

    assert_received {:dialled, dialled, 80}
    assert dialled == @public, "the proxy dialled #{inspect(dialled)}, not the checked answer"
    assert answer =~ "<h1>fixture</h1>"
  end

  defp ipv4, do: tuple({octet(), octet(), octet(), octet()})
  defp octet, do: integer(0..255)
  defp group, do: integer(0..0xFFFF)

  defp ipv6 do
    one_of([
      tuple({group(), group(), group(), group(), group(), group(), group(), group()}),
      # The prefixes `refused_class/1` names, so a run meets each of them.
      bind(
        {member_of([0xFE80, 0xFC00, 0xFF02, 0x2002, 0x0064, 0x2001, 0]), group(), group()},
        fn {a, b, c} -> constant({a, b, 0, 0, 0, 0xFFFF * rem(c, 2), c, 1}) end
      )
    ])
  end

  @tag subject: "LagrangeBrowser.EgressProxy/refuses-exactly-what-policy-refuses"
  property "refuses exactly the addresses its destination policy refuses, IPv4 and IPv6" do
    test = self()

    # Each connection's handler asks the test process for the address this
    # run generated.
    lookup = fn "generated.example" ->
      send(test, {:lookup, self()})

      receive do
        {:address, address} -> {:ok, [address]}
      after
        2_000 -> {:error, :nxdomain}
      end
    end

    connect = fn address, _port ->
      send(test, {:dialled, address})
      {:error, :econnrefused}
    end

    {_pid, path} = proxy(resolver: lookup, connect: connect)

    capture_log(fn ->
      check all(address <- one_of([ipv4(), ipv6()]), max_runs: 200) do
        task = Task.async(fn -> ask(path, "GET http://generated.example/ HTTP/1.1\r\n\r\n") end)
        assert_receive {:lookup, handler}, 2_000
        send(handler, {:address, address})
        answer = Task.await(task)

        case LagrangeBrowser.TestPolicy.refused_class(address) do
          nil ->
            assert_receive {:dialled, ^address}, 2_000
            assert answer =~ ~r{^HTTP/1\.1 502}

          class ->
            refute_received {:dialled, _}
            assert refused(answer) == Atom.to_string(class), inspect(address)
        end
      end
    end)
  end

  # An upstream that keeps every connection alive and answers each request
  # on it, telling the test what it was asked.
  defp keep_alive_fixture(test) do
    {:ok, listen} = :gen_tcp.listen(0, [:binary, active: false, reuseaddr: true])
    {:ok, port} = :inet.port(listen)

    pid =
      spawn_link(fn ->
        {:ok, client} = :gen_tcp.accept(listen)
        keep_serving(client, test)
      end)

    :ok = :gen_tcp.controlling_process(listen, pid)
    port
  end

  defp keep_serving(client, test) do
    case :gen_tcp.recv(client, 0, 5_000) do
      {:ok, bytes} ->
        send(test, {:upstream_read, bytes})
        body = "kept"

        :gen_tcp.send(
          client,
          "HTTP/1.1 200 OK\r\ncontent-length: #{byte_size(body)}\r\nconnection: keep-alive\r\n" <>
            "keep-alive: timeout=30\r\n\r\n" <> body
        )

        keep_serving(client, test)

      {:error, _closed} ->
        :ok
    end
  end

  @tag subject: "LagrangeBrowser.EgressProxy/one-request-per-connection-second"
  test "one request per connection: a second request down a kept-alive connection never leaves",
       %{} do
    test = self()
    port = keep_alive_fixture(test)

    {_pid, path} =
      proxy(
        resolver: fn
          "site.example" -> {:ok, [@public]}
          "internal.example" -> {:ok, [{10, 0, 0, 1}]}
        end,
        connect: fn address, _port ->
          send(test, {:dialled, address})
          :gen_tcp.connect({127, 0, 0, 1}, port, [:binary, active: true], 2_000)
        end
      )

    # A body, then a second request for another host in the same write.
    answer =
      ask(
        path,
        "POST http://site.example/form HTTP/1.1\r\ncontent-length: 5\r\n" <>
          "connection: keep-alive\r\n\r\nhello" <>
          "GET http://internal.example/ HTTP/1.1\r\n\r\n"
      )

    [head, _body] = String.split(answer, "\r\n\r\n", parts: 2)
    assert head =~ ~r/^HTTP\/1\.1 200/
    assert head =~ "connection: close"
    refute head =~ ~r/keep-alive/i

    assert_receive {:upstream_read, forwarded}, 2_000
    assert forwarded =~ ~r"^POST http://site.example/form"
    assert String.ends_with?(forwarded, "\r\n\r\nhello")
    refute forwarded =~ "internal.example"
    refute_received {:upstream_read, _}

    assert_received {:dialled, @public}
    refute_received {:dialled, _}
  end

  @tag subject: "LagrangeBrowser.EgressProxy/client-leaves-while-tunnel-dialled"
  test "a client that leaves while its tunnel is dialled closes the dialled upstream" do
    test = self()
    {:ok, listen} = :gen_tcp.listen(0, [:binary, active: false, reuseaddr: true])
    {:ok, port} = :inet.port(listen)

    {_pid, path} =
      proxy(
        resolver: fn "site.example" -> {:ok, [@public]} end,
        connect: fn _address, _port ->
          send(test, {:dialling, self()})
          receive do: (:go -> :ok)
          :gen_tcp.connect({127, 0, 0, 1}, port, [:binary, active: true], 2_000)
        end
      )

    {:ok, client} = :gen_tcp.connect({:local, path}, 0, [:binary, active: false], 2_000)
    :ok = :gen_tcp.send(client, "CONNECT site.example:443 HTTP/1.1\r\n\r\n")
    assert_receive {:dialling, handler}, 2_000
    ref = Process.monitor(handler)

    :ok = :gen_tcp.close(client)
    send(handler, :go)

    {:ok, upstream} = :gen_tcp.accept(listen, 2_000)
    assert {:error, :closed} = :gen_tcp.recv(upstream, 0, 2_000)
    assert_receive {:DOWN, ^ref, :process, ^handler, {:shutdown, :local_closed}}, 2_000
  end
end
