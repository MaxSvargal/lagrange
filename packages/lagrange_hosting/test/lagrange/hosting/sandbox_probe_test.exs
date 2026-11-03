defmodule Lagrange.Hosting.SandboxProbeTest do
  @moduledoc "The sandbox launch probe is the platform's (`deployment/FR-218`)."
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Hosting.SandboxProbe
  alias Lagrange.Hosting.Test.Mechanism

  @moduletag :tmp_dir

  @template Path.expand(
              "../../../priv/ansible/roles/builder_platform/templates/product-probe@.service.j2",
              __DIR__
            )

  @tag scenario: "deployment/FR-218/S1"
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

  @tag scenario: "deployment/FR-218/S2"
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

  @tag scenario: "deployment/FR-218/S3"
  test "a sandbox that does not provision fails the probe with the reason on standard error" do
    Mechanism.install(:failing)

    assert {:error, :mechanism_error} = answer = SandboxProbe.probe(Mechanism)
    assert [:provision] = for({callback, _sandbox} <- Mechanism.calls(), do: callback)

    assert capture_io(:stderr, fn -> assert :error = SandboxProbe.report(answer) end) =~
             "probe_sandbox: FAILED -- :mechanism_error"
  end

  @tag scenario: "deployment/FR-218/S4"
  test "the probe launches through the gateway client once a socket is configured" do
    with_config(:ex_sandbox, gateway_client: [])
    assert SandboxProbe.mechanism() == ExSandbox.Mechanism.Beam

    with_config(:ex_sandbox, gateway_client: [socket_path: "/run/ex-sandbox/gateway.sock"])
    assert SandboxProbe.mechanism() == ExSandbox.Mechanism.Gateway
  end
end
