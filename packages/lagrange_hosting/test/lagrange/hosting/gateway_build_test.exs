defmodule Lagrange.Hosting.GatewayBuildTest do
  @moduledoc """
  The after_build step records the wire versions of the built release and of the gateway
  release it builds (`deployment/FR-222`, `deployment/FR-274`).
  """
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @step Path.expand("../../../priv/bin/gateway-build.sh", __DIR__)
  @protocol Path.expand("../../fixtures/gateway_wire_protocol.txt", __DIR__)

  defp put(path, body, mode \\ 0o644) do
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
    File.chmod!(path, mode)
  end

  defp ebin(dir) do
    src = Path.join(dir, "protocol.ex")
    ebin = Path.join(dir, "ebin")
    File.mkdir_p!(ebin)
    File.cp!(@protocol, src)

    {_, 0} = System.cmd("elixirc", ["-o", ebin, src], stderr_to_stdout: true)
    ebin
  end

  defp build(dir, opts \\ []) do
    {out, status, release, gateway} = run(dir, opts)
    assert status == 0, out
    {release, gateway}
  end

  defp run(dir, opts) do
    checkout = Path.join(dir, "checkout")
    release = Path.join(dir, "opt/releases/" <> String.duplicate("c", 40))
    gateway = Path.join(dir, "gateway")
    File.mkdir_p!(checkout)
    File.mkdir_p!(release)
    File.mkdir_p!(gateway)
    ebin = if opts[:ex_sandbox], do: ebin(dir), else: ""

    if opts[:ex_sandbox] do
      put(Path.join(checkout, "deps/ex_sandbox/mix.exs"), ~s(  @version "1.10.0"\n))

      put(
        Path.join(checkout, "mix.lock"),
        if(opts[:unlocked],
          do: "%{}\n",
          else:
            ~s(  "ex_sandbox": {:git, "/srv/git/ex_sandbox.git", "56441aff58cf900dbacc8b3cf135bab902f28c37", []},\n)
        )
      )

      File.mkdir_p!(Path.join(release, "lib/ex_sandbox-1.10.0"))
      File.cp_r!(ebin, Path.join(release, "lib/ex_sandbox-1.10.0/ebin"))
    end

    stubs = Path.join(dir, "stubs")

    put(
      Path.join(stubs, "mix"),
      """
      #!/bin/sh
      [ "$1" = release ] || exit 0
      #{if opts[:release_fails], do: "exit 1", else: ""}
      mkdir -p "$5/bin" "$5/erts-0/bin" "$5/lib/ex_sandbox-1.10.0"
      printf '#!/bin/sh\\n' >"$5/erts-0/bin/erlexec"
      chmod +x "$5/erts-0/bin/erlexec"
      cp -R "#{ebin}" "$5/lib/ex_sandbox-1.10.0/ebin"
      printf '#!/bin/sh\\n' >"$5/bin/$2"
      chmod +x "$5/bin/$2"
      """,
      0o755
    )

    {out, status} =
      System.cmd(@step, [],
        cd: checkout,
        stderr_to_stdout: true,
        env: [
          {"PATH", stubs <> ":" <> System.get_env("PATH")},
          {"LAGRANGE_PRODUCT", "demo"},
          {"LAGRANGE_RELEASE_DIR", release},
          {"LAGRANGE_GATEWAY_ROOT", gateway},
          {"LAGRANGE_ELIXIR", System.find_executable("elixir")}
        ]
      )

    {out, status, release, gateway}
  end

  @tag scenario: "deployment/FR-274/S1"
  test "the release records its client's version and the gateway the versions it speaks",
       %{tmp_dir: dir} do
    {release, gateway} = build(dir, ex_sandbox: true)

    assert File.read!(Path.join(release, "GATEWAY_WIRE")) == "3\n"
    assert File.read!(Path.join(gateway, "1.10.0-56441aff58cf/GATEWAY_WIRE")) == "3 2\n"
  end

  @tag scenario: "deployment/FR-342/S3"
  test "the release records the gateway release it locks", %{tmp_dir: dir} do
    {release, _gateway} = build(dir, ex_sandbox: true)

    assert File.read!(Path.join(release, "GATEWAY_ID")) == "1.10.0-56441aff58cf\n"
  end

  test "a release without ex_sandbox records nothing and builds no gateway", %{tmp_dir: dir} do
    {release, gateway} = build(dir)

    refute File.exists?(Path.join(release, "GATEWAY_WIRE"))
    refute File.exists?(Path.join(release, "GATEWAY_ID"))
    assert File.ls!(gateway) == []
  end

  test "a checkout whose lock names no gateway release stops the build", %{tmp_dir: dir} do
    {out, 1, release, _gateway} = run(dir, ex_sandbox: true, unlocked: true)

    assert out =~ "name no gateway release (VERSION-REF12); the build stops"
    refute File.exists?(Path.join(release, "GATEWAY_ID"))
  end

  test "a gateway release that does not build stops the build", %{tmp_dir: dir} do
    {out, 1, _release, gateway} = run(dir, ex_sandbox: true, release_fails: true)

    assert out =~ "gateway release 1.10.0-56441aff58cf did not build"
    assert out =~ "gateway release 1.10.0-56441aff58cf is not installed; the build stops"
    assert File.ls!(gateway) == []
  end
end
