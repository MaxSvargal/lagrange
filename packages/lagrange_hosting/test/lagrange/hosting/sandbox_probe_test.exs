defmodule Lagrange.Hosting.SandboxProbeTest do
  @moduledoc "The sandbox launch probe is the platform's (`deployment/FR-232`)."
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Hosting.SandboxProbe
  alias Lagrange.Hosting.Test.Mechanism

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @template Path.expand(
              "../../../priv/ansible/roles/builder_platform/templates/product-probe@.service.j2",
              __DIR__
            )

  @tag scenario: "deployment/FR-232/S1"
  test "the probe unit evaluates the platform's probe and names no product module" do
    [exec] =
      @template
      |> File.read!()
      |> String.split("\n")
      |> Enum.filter(&String.starts_with?(&1, "ExecStart="))

    assert exec =~ "eval Lagrange.Hosting.SandboxProbe.run()"
    refute exec =~ "lagrange_release_module"
    refute exec =~ "probe_sandbox"
  end

  @tag scenario: "deployment/FR-232/S2"
  test "a sandbox that boots passes the probe and leaves no storage behind", %{tmp_dir: dir} do
    Mechanism.install()
    with_config(:ex_sandbox, beam: [storage_root: dir])
    File.mkdir_p!(Path.join([dir, "probe-a", "code"]))

    assert {:ok, root} = answer = SandboxProbe.probe(Mechanism, id: "probe-a")
    assert to_string(root) == to_string(:code.root_dir())
    assert Mechanism.calls("probe-a") == [:provision, :call, :destroy]
    refute File.exists?(Path.join(dir, "probe-a"))

    assert capture_io(fn -> assert :ok = SandboxProbe.report(answer) end) ==
             "probe_sandbox: ok -- a sandbox booted from #{root} and was stopped\n"
  end

  @tag scenario: "deployment/FR-232/S3"
  test "a sandbox that does not provision fails the probe with the reason on standard error" do
    Mechanism.install(:failing)

    assert {:error, :mechanism_error} = answer = SandboxProbe.probe(Mechanism)
    assert [:provision] = for({callback, _sandbox} <- Mechanism.calls(), do: callback)

    assert capture_io(:stderr, fn -> assert :error = SandboxProbe.report(answer) end) =~
             "probe_sandbox: FAILED -- :mechanism_error"
  end

  @tag scenario: "deployment/FR-232/S4"
  test "the probe launches through the gateway client once a socket is configured" do
    with_config(:ex_sandbox, gateway_client: [])
    assert SandboxProbe.mechanism() == ExSandbox.Mechanism.Beam

    with_config(:ex_sandbox, gateway_client: [socket_path: "/run/ex-sandbox/gateway.sock"])
    assert SandboxProbe.mechanism() == ExSandbox.Mechanism.Gateway
  end

  @tag scenario: "deployment/FR-233/S2"
  test "a missing gating capability prints NO on its row and the verdict is an error" do
    answer = SandboxProbe.capabilities()
    assert Enum.map(answer.capabilities, & &1.name) == ExSandbox.Capability.known()

    assert answer.blocking ==
             for(row <- answer.capabilities, row.gating and not row.available, do: row.name)

    missing = %{
      answer
      | capabilities: [
          %{name: :user_namespaces, available: false, gating: true, detail: "clone refused"},
          %{name: :landlock, available: true, gating: false, detail: "ABI 4"}
        ],
        blocking: [:user_namespaces]
    }

    {verdict, out} = with_io(fn -> SandboxProbe.report_capabilities(missing) end)
    assert verdict == :error
    assert out =~ "tier: #{answer.tier}"
    assert out =~ "NO  gating  user_namespaces\n                 clone refused"
    assert out =~ ~r/ok\s+landlock/
    assert out =~ "this host CANNOT confine; missing, and gating: user_namespaces"
  end

  @tag subject: "Lagrange.Hosting.Probe.serves/3"
  test "a route that answers 200 and keeps streaming is served at the deadline" do
    {:ok, listen} = :gen_tcp.listen(0, [:binary, active: false, ip: {127, 0, 0, 1}])
    {:ok, port} = :inet.port(listen)

    server =
      spawn(fn ->
        {:ok, client} = :gen_tcp.accept(listen)
        :gen_tcp.send(client, "HTTP/1.1 200 OK\r\ntransfer-encoding: chunked\r\n\r\n")
        stream(client)
      end)

    :ok = :gen_tcp.controlling_process(listen, server)
    on_exit(fn -> Process.exit(server, :kill) end)

    {micros, answer} =
      :timer.tc(fn ->
        Lagrange.Hosting.Probe.serves("127.0.0.1:#{port}", ["/"], deadline: 1_000)
      end)

    assert answer == :ok
    assert micros < 2_000_000
  end

  defp stream(client) do
    case :gen_tcp.send(client, "1\r\nx\r\n") do
      :ok ->
        receive do
        after
          100 -> stream(client)
        end

      {:error, _closed} ->
        :ok
    end
  end
end
