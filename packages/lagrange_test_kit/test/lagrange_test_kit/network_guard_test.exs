defmodule LagrangeTestKit.NetworkGuardTest do
  @moduledoc "`testing/FR-922/S1`: the guard refuses a request to an outside host."

  # Sync: node_global -- Req's default options are node-wide
  use ExUnit.Case, async: false

  import LagrangeTestKit.Env, only: [with_env: 1]

  alias LagrangeTestKit.NetworkGuard
  alias LagrangeTestKit.NetworkGuard.Refused

  @log Path.join(Mix.Project.build_path(), "network_guard.log")

  setup do
    options = Req.default_options()
    NetworkGuard.install(hosts: ["db.internal"], excluded: [])
    on_exit(fn -> Req.default_options(options) end)
  end

  defp logged_since(size) do
    @log |> File.read!() |> binary_part(size, File.stat!(@log).size - size)
  end

  defp log_size do
    case File.stat(@log) do
      {:ok, stat} -> stat.size
      {:error, :enoent} -> 0
    end
  end

  @tag scenario: "testing/FR-922/S1"
  @tag subject: "LagrangeTestKit.NetworkGuard.Refused/an-untagged-test-reaching-an-outside-host"
  test "an untagged test reaching an outside host fails naming it" do
    error =
      assert_raise Refused, fn ->
        Req.get!("http://198.51.100.7/", retry: false)
      end

    assert Exception.message(error) =~ "198.51.100.7"
  end

  @tag subject: "LagrangeTestKit.NetworkGuard.Refused/message-drops-query-and-userinfo"
  test "the refusal drops a query and credentials from the URL it shows" do
    error =
      assert_raise Refused, fn ->
        Req.get!("http://user:secret@198.51.100.7/path?token=abc", retry: false)
      end

    message = Exception.message(error)
    assert message =~ "http://198.51.100.7/path"
    refute message =~ "secret"
    refute message =~ "abc"
  end

  @tag subject: "LagrangeTestKit.NetworkGuard/stub-never-reaches-guard"
  test "a stubbed request never reaches the guard" do
    plug = fn conn -> Plug.Conn.send_resp(conn, 200, "stubbed") end

    assert %{status: 200, body: "stubbed"} = Req.get!("http://198.51.100.7/", plug: plug)
  end

  @tag subject: "LagrangeTestKit.NetworkGuard.allowed?/1"
  test "the run's own hosts go through" do
    for host <- ~w(localhost LOCALHOST 127.0.0.1 127.8.8.8 ::1 0.0.0.0 app.localhost app.test) do
      assert NetworkGuard.allowed?(host), host
    end

    assert NetworkGuard.allowed?("db.internal")
    refute NetworkGuard.allowed?("198.51.100.7")
    refute NetworkGuard.allowed?("example.com")
    refute NetworkGuard.allowed?("localhost.example.com")
  end

  @tag subject: "LagrangeTestKit.NetworkGuard.unguarded?/2"
  test "only a declared network or model tier left in unguards the run" do
    refute NetworkGuard.unguarded?([], [:machine_global])
    refute NetworkGuard.unguarded?([:network, :model], [:network, :model])
    assert NetworkGuard.unguarded?([:model], [:network, :model])
    assert NetworkGuard.unguarded?([:network], [:network, :model])
  end

  @tag subject: "LagrangeTestKit.NetworkGuard/record-lists-hits-fails-nothing"
  test "LAGRANGE_NETWORK_GUARD=record lists the hit and fails nothing" do
    with_env(LAGRANGE_NETWORK_GUARD: "record")
    size = log_size()

    assert {:error, _unreachable} =
             Req.get("http://198.51.100.8/", retry: false, connect_options: [timeout: 50])

    assert logged_since(size) =~ ~r/\A198\.51\.100\.8\t.*network_guard_test\.exs:\d+\n\z/
  end
end
