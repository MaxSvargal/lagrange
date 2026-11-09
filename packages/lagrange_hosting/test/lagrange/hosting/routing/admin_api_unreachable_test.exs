defmodule Lagrange.Hosting.Routing.AdminApiUnreachableTest do
  @moduledoc """
  The proxy's admin API is unreachable over the network, and live over its
  socket — in the same run. 🔒

  ## Why this is a hard gate

  A tenant that reaches the admin API can point **another tenant's hostname at
  its own sandbox**, defeating `FR-006`. The proxy attaches to sandbox networks,
  so any TCP listener it holds is reachable from tenant code.

  ## ⚠️ A failed connection is not evidence

  "The connection failed" passes identically when the proxy is not running, the
  sandbox has no network, or the probe points at the wrong address. So this
  module asserts **both directions in one run**: `200` over the unix socket, and
  unreachable over TCP. The first is what makes the second mean anything.

  ## Two independent barriers, asserted separately

  1. **No TCP listener at all** — port 2019 absent from `/proc/net/tcp`, not
     merely "connection refused".
  2. **Filesystem permissions** — the socket (`0660`, group `caddy`) is never
     world-anything, and its directory is never world-writable. The host's
     `RuntimeDirectoryMode=0750` does not hold on this harness's docker volume
     (0755), so the `platform` role's caddy tasks assert it on the host.
  """
  # Sync: node_global -- replaces the one real Caddy's whole route set.
  use ExUnit.Case, async: false
  # guards: unstated -- the proxy's admin API answers on its socket and on no network port

  alias Lagrange.Hosting.Routing.CaddyClient

  @moduletag :integration_caddy

  @admin_port 2019
  # `/proc/net/tcp` renders ports in uppercase hex.
  @admin_port_hex "07E3"

  describe "🔒 the admin API is live over its socket (T040, the control)" do
    @tag subject: "Lagrange.Hosting.Routing.CaddyClient/answers-over-unix-socket"
    test "it answers over the unix socket" do
      # ⚠️ Load-bearing. Without this assertion every refusal below is
      # satisfied by Caddy simply being down.
      assert {:ok, routes} = list_routes()
      assert is_list(routes), "expected a route list from the admin API"
    end

    @tag subject: "Lagrange.Hosting.Routing.CaddyClient/genuinely-writable-merely-readable"
    test "it is genuinely writable, not merely readable" do
      # A read-only reachability check would pass against an admin API that
      # cannot be used to reprogram routing -- which is the capability the
      # boundary exists to contain. This proves the reachable API is the
      # dangerous one.
      hostname = "t040-control.test"

      assert {:ok, 1} =
               CaddyClient.replace_routes([%{hostname: hostname, upstream: "127.0.0.1:9"}])

      assert {:ok, routes} = list_routes()
      assert [%{"@id" => id} = route | _] = routes
      assert String.starts_with?(id, CaddyClient.route_id(""))
      assert inspect(route) =~ hostname

      assert {:ok, 0} = CaddyClient.replace_routes([])
    end
  end

  describe "🔒 the socket is a grant, not an open door (barrier 2)" do
    @tag subject:
           "Lagrange.Hosting.Routing.CaddyClient/neither-socket-nor-directory-reachable-every-account"
    test "neither the socket nor its directory is reachable by every account" do
      socket = CaddyClient.admin_socket()
      directory = Path.dirname(socket)

      # ⚠️ The control again: without this the two mode assertions below are
      # satisfied by a socket nobody created.
      assert {:ok, %File.Stat{type: :other}} = File.stat(socket),
             "#{socket} is not a socket, so the modes below grade nothing"

      assert {:ok, %File.Stat{mode: socket_mode}} = File.stat(socket)
      assert {:ok, %File.Stat{mode: directory_mode}} = File.stat(directory)

      # 0o007: any bit for "other". Asserted as an absence of world access
      # rather than as an exact mode, because the exact mode legitimately
      # differs between this harness and the native host (0660 plus the caddy
      # group) and a test pinned to one would fail on the other while grading
      # nothing extra.
      assert Bitwise.band(socket_mode, 0o007) == 0,
             "#{socket} is world-accessible (mode #{Integer.to_string(socket_mode, 8)}); " <>
               "the admin API is a full configuration-rewrite capability"

      # ⚠️ World-WRITABLE, not world-searchable: the host's 0750 does not hold on
      # this harness's docker volume (0755). A world-writable directory is a
      # hole in either: whoever can write it can replace the socket.
      assert Bitwise.band(directory_mode, 0o002) == 0,
             "#{directory} is world-writable " <>
               "(mode #{Integer.to_string(directory_mode, 8)}), so the socket can be " <>
               "replaced by anyone"
    end
  end

  describe "🔒 the admin API is absent from the network (T040, R11)" do
    @tag subject: "Lagrange.Hosting.Routing.CaddyClient/port-2019-does-appear-proc-net-tcp"
    test "port 2019 does not appear in /proc/net/tcp or /proc/net/tcp6" do
      # Absent, not "refused". A refusal is what a firewall produces, and a
      # firewall is a rule someone can remove; an absent listener is structural.
      listening = read_proc_net_ports()

      refute @admin_port_hex in listening,
             "port #{@admin_port} is bound somewhere in this network namespace. " <>
               "A TCP admin bind is reachable from tenant code, and the admin API " <>
               "is a full configuration-rewrite capability (R11)."
    end

    @tag subject: "Lagrange.Hosting.Routing.CaddyClient/connecting-admin-port-over-tcp-fails"
    test "connecting to the admin port over TCP fails" do
      # On its own this proves nothing -- see the moduledoc. It is meaningful
      # only alongside the socket assertions above, in this same run.
      assert {:error, _} = :gen_tcp.connect(~c"127.0.0.1", @admin_port, [:binary], 1_000)
    end

    @tag subject: "Lagrange.Hosting.Routing.CaddyClient/proc-files-were-actually-readable"
    test "the proc files were actually readable" do
      # Without this the port check passes vacuously wherever /proc is absent
      # -- which includes every macOS run, where this file is excluded anyway,
      # and would include a misconfigured container where it is not.
      assert File.exists?("/proc/net/tcp"),
             "/proc/net/tcp is missing, so the port assertion above proved nothing"

      assert length(read_proc_net_ports()) > 0,
             "no listening ports found at all; /proc/net/tcp is not being parsed"
    end
  end

  # Local port is the second column, `address:port` in hex.
  defp read_proc_net_ports do
    ["/proc/net/tcp", "/proc/net/tcp6"]
    |> Enum.flat_map(fn path ->
      case File.read(path) do
        {:ok, contents} -> parse_ports(contents)
        {:error, _} -> []
      end
    end)
  end

  defp parse_ports(contents) do
    contents
    |> String.split("\n", trim: true)
    |> Enum.drop(1)
    |> Enum.flat_map(fn line ->
      case line |> String.split(~r/\s+/, trim: true) |> Enum.at(1) do
        nil -> []
        local -> local |> String.split(":") |> Enum.drop(1)
      end
    end)
  end

  defp list_routes do
    Finch.build(
      :get,
      CaddyClient.admin_url("/config/apps/http/servers/srv0/routes"),
      [],
      nil,
      unix_socket: CaddyClient.admin_socket()
    )
    |> Finch.request(Lagrange.Hosting.Routing.CaddyFinch)
    |> case do
      {:ok, %{status: 200, body: body}} -> {:ok, Jason.decode!(body) || []}
      other -> {:error, other}
    end
  end
end
