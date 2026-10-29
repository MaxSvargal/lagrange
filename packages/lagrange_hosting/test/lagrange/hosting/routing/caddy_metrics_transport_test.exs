defmodule Lagrange.Hosting.Routing.CaddyMetricsTransportTest do
  @moduledoc """
  `metrics/1` reaches the admin API the same way `replace_routes/2` does, and
  no other way. 🔒

  ## Why this is a security test and not a plumbing test

  R11 is the reason the admin API has no TCP listener: the proxy attaches to
  tenant networks to reach sandboxes, so any port it holds is reachable from
  tenant code, and the admin API is a full configuration-rewrite capability. A
  tenant that reaches it points another tenant's hostname at itself.

  Adding a **metrics** read is exactly the kind of change that erodes that,
  because Prometheus scraping is conventionally a port. So this asserts the new
  call goes over the socket, and it asserts it in the way
  `AdminApiUnreachableTest` establishes as meaningful: with a positive control.
  The stub answers over a unix socket in the same run, so "it worked" and "no
  TCP was possible" are both demonstrated rather than one being inferred from
  the other's absence.

  ## The proof that no TCP connection was opened

  The URL `CaddyClient` builds is `http://caddy-admin/...`, and `caddy-admin`
  is not a resolvable name -- asserted below. A request that had fallen back to
  ordinary TCP could not have reached the stub at all; it would have failed at
  resolution. So a successful body from a listener bound to a **filesystem
  path** is positive evidence of the transport, not merely the absence of
  evidence for another one.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- proxy metrics are read over the admin socket, never over TCP

  alias Lagrange.Hosting.Routing.CaddyClient

  @exposition """
  # TYPE caddy_http_requests_total counter
  caddy_http_requests_total{code="200",host="a.example.com",server="srv0"} 5
  """

  setup do
    # ⚠️ A short path. A unix socket path is limited to ~104 bytes by the
    # kernel, and the repository's own tmp directory under a worktree is long
    # enough to exceed it.
    path = Path.join("/tmp", "axm-#{System.unique_integer([:positive])}.sock")
    on_exit(fn -> File.rm(path) end)

    {:ok, listen} =
      :gen_tcp.listen(0, [
        {:ifaddr, {:local, path}},
        :binary,
        {:packet, :http_bin},
        {:active, false},
        {:reuseaddr, true}
      ])

    test = self()
    server = spawn_link(fn -> accept_loop(listen, test) end)

    on_exit(fn ->
      Process.unlink(server)
      Process.exit(server, :kill)
      :gen_tcp.close(listen)
    end)

    %{socket_path: path}
  end

  describe "🔒 the metrics read is over the unix socket" do
    @tag subject: "Lagrange.Hosting.Routing.CaddyClient/body-comes-back-verbatim"
    test "the body comes back verbatim", %{socket_path: path} do
      assert {:ok, body} = CaddyClient.metrics(admin_socket: path)
      assert body == @exposition

      # The control: the request really arrived at a listener bound to a
      # filesystem path. Without this the assertion above could be satisfied by
      # any transport at all.
      assert_receive {:stub_request, :GET, "/metrics"}, 2_000
    end

    @tag subject: "Lagrange.Hosting.Routing.CaddyClient/same-transport-replace-routes-2-uses"
    test "it is the same transport replace_routes/2 uses", %{socket_path: path} do
      # ⚠️ Two calls, one stub socket: the metrics read acquires no client, pool
      # or address of its own. A second transport is how R11 erodes -- by a new
      # call that needed one.
      route = %{hostname: "a.example.com", upstream: "127.0.0.1:9"}
      assert {:ok, 1} = CaddyClient.replace_routes([route], admin_socket: path)

      assert_receive {:stub_request, :GET, "/config/apps/http/servers/srv0"}, 2_000
      assert_receive {:stub_request, :POST, "/config/apps/http/servers/srv0"}, 2_000

      assert {:ok, _body} = CaddyClient.metrics(admin_socket: path)
      assert_receive {:stub_request, :GET, "/metrics"}, 2_000
    end

    @tag subject: "Lagrange.Hosting.Routing.CaddyClient/url-s-authority-resolvable-so-tcp-path"
    test "the URL's authority is not resolvable, so no TCP path exists" do
      # `http://caddy-admin` is a placeholder the socket option replaces. If it
      # ever became a real name, the calls above would have a network route as
      # well as a socket -- which is the state R11 forbids.
      assert CaddyClient.admin_url("/metrics") == "http://caddy-admin/metrics"

      assert {:error, _} = :inet.gethostbyname(~c"caddy-admin")
    end

    @tag subject:
           "Lagrange.Hosting.Routing.CaddyClient/absent-socket-unreachable-proxy-empty-answer"
    test "an absent socket is an unreachable proxy, not an empty answer" do
      # The failure the scrape must be able to distinguish. A `{:ok, ""}` here
      # would parse as `:unparseable` anyway, but the distinction belongs at
      # the transport where the cause is actually known.
      missing = "/tmp/lagrange-absent-#{System.unique_integer([:positive])}.sock"

      assert {:error, {:admin_api_unreachable, _}} = CaddyClient.metrics(admin_socket: missing)
    end
  end

  defp accept_loop(listen, test) do
    case :gen_tcp.accept(listen) do
      {:ok, socket} ->
        serve(socket, test)
        accept_loop(listen, test)

      {:error, _closed} ->
        :ok
    end
  end

  defp serve(socket, test) do
    with {:ok, {:http_request, method, {:abs_path, path}, _version}} <- :gen_tcp.recv(socket, 0) do
      length = drain_headers(socket, 0)
      drain_body(socket, length)
      send(test, {:stub_request, method, path})
      respond(socket, method, path)
    end

    :gen_tcp.close(socket)
  end

  defp drain_headers(socket, length) do
    case :gen_tcp.recv(socket, 0) do
      {:ok, {:http_header, _, :"Content-Length", _, value}} ->
        drain_headers(socket, String.to_integer(value))

      {:ok, {:http_header, _, _field, _, _value}} ->
        drain_headers(socket, length)

      {:ok, :http_eoh} ->
        length

      {:error, _reason} ->
        length
    end
  end

  defp drain_body(_socket, 0), do: :ok

  defp drain_body(socket, length) do
    :inet.setopts(socket, packet: :raw)
    :gen_tcp.recv(socket, length, 2_000)
    :ok
  end

  # `replace_routes/2` reads a server and writes it back; the metrics read
  # wants a body. One stub answers all three because the point is which socket
  # carried them, not what the proxy would really have said.
  defp respond(socket, :GET, "/metrics"), do: send_resp(socket, "200 OK", @exposition)
  defp respond(socket, :GET, _server), do: send_resp(socket, "200 OK", ~s({"routes":[]}))
  defp respond(socket, _method, _path), do: send_resp(socket, "200 OK", "{}")

  defp send_resp(socket, status, body) do
    :inet.setopts(socket, packet: :raw)

    :gen_tcp.send(socket, [
      "HTTP/1.1 ",
      status,
      "\r\ncontent-type: text/plain\r\ncontent-length: ",
      Integer.to_string(byte_size(body)),
      "\r\nconnection: close\r\n\r\n",
      body
    ])
  end
end
