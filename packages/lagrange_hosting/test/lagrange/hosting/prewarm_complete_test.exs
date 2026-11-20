defmodule Lagrange.Hosting.PrewarmCompleteTest do
  @moduledoc """
  `sandbox/FR-318`: a workspace takes the prebuilt set only when the set's
  completion marker holds the checksum of the set's own `mix.lock`.
  """
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Hosting.Schema

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: tmp} do
    prewarm = Path.join(tmp, "prewarm")
    app = Path.join(tmp, "app")
    File.mkdir_p!(Path.join(prewarm, "deps/foo"))
    File.mkdir_p!(Path.join(prewarm, "_build/dev/lib/foo/ebin"))
    File.write!(Path.join(prewarm, "mix.lock"), ~s(%{"foo": {}}\n))
    File.mkdir_p!(app)

    with_config(:lagrange_hosting, [{Schema, prewarm_dir: prewarm}])
    %{app: app, prewarm: prewarm}
  end

  @tag subject: "sandbox/FR-318/S1"
  test "a set whose marker matches its lock is copied", ctx do
    sh!(ctx.prewarm, "cksum <mix.lock >.complete")

    assert {_output, 0} = sh(ctx.app, Schema.prewarm_command())

    assert File.dir?(Path.join(ctx.app, "deps/foo"))
    assert File.dir?(Path.join(ctx.app, "_build/dev/lib/foo/ebin"))
  end

  @tag subject: "sandbox/FR-318/S2"
  test "a set with no marker is not copied, and the start says so", ctx do
    assert {output, 0} = sh(ctx.app, Schema.prewarm_command())

    refute File.exists?(Path.join(ctx.app, "deps"))
    refute File.exists?(Path.join(ctx.app, "_build"))
    assert output =~ "so it is not copied"
  end

  @tag subject: "sandbox/FR-318/S2"
  test "a set whose lock moved after its marker is not copied", ctx do
    sh!(ctx.prewarm, "cksum <mix.lock >.complete")
    File.write!(Path.join(ctx.prewarm, "mix.lock"), ~s(%{"foo": {}, "bar": {}}\n))

    assert {_output, 0} = sh(ctx.app, Schema.prewarm_command())

    refute File.exists?(Path.join(ctx.app, "deps"))
  end

  @tag subject: "sandbox/FR-318/S2"
  test "no prebuilt set at all is not copied, and the start says so", ctx do
    File.rm_rf!(ctx.prewarm)

    assert {output, 0} = sh(ctx.app, Schema.prewarm_command())

    refute File.exists?(Path.join(ctx.app, "deps"))
    assert output =~ "is missing"
  end

  @tag subject: "sandbox/FR-318/S2"
  test "a set built for another lock than the workspace lock is not copied", ctx do
    sh!(ctx.prewarm, "cksum <mix.lock >.complete")
    File.write!(Path.join(ctx.app, "mix.lock"), ~s(%{"bar": {}}\n))

    assert {output, 0} = sh(ctx.app, Schema.prewarm_command())

    refute File.exists?(Path.join(ctx.app, "deps"))
    assert output =~ "another mix.lock"
  end

  describe "sandbox/FR-318 the host build" do
    setup %{tmp_dir: tmp} do
      bin = Path.join(tmp, "stubs")
      File.mkdir_p!(bin)

      stub(bin, "bwrap", """
      #!/bin/sh
      while [ "$1" != "--bind" ]; do shift; done
      stage=$2
      [ -f #{tmp}/fail-build ] && exit 1
      mkdir -p "$stage/deps/foo" "$stage/_build/dev/lib/foo/ebin"
      """)

      for owner <- ~w(chown chmod), do: stub(bin, owner, "#!/bin/sh\nexit 0\n")
      lock = ~s(%{"foo": {}}\n)

      env = [
        {"PATH", bin <> ":" <> System.get_env("PATH")},
        {"MIX_EXS_BASE64", Base.encode64("defmodule P.MixProject do end\n")},
        {"MIX_LOCK_BASE64", Base.encode64(lock)},
        {"ERLANG", tmp},
        {"ELIXIR", tmp},
        {"DEST", Path.join(tmp, "set")},
        {"INPUTS", "inputs"}
      ]

      %{env: env, dest: Path.join(tmp, "set")}
    end

    @tag subject: "sandbox/FR-318/S1"
    test "a full build writes the marker of its lock", ctx do
      assert {_output, 0} = build(ctx)

      {cksum, 0} = System.cmd("sh", ["-c", "cksum <mix.lock"], cd: ctx.dest)
      assert File.read!(Path.join(ctx.dest, ".complete")) == cksum
      assert File.dir?(Path.join(ctx.dest, "deps/foo"))
    end

    @tag subject: "sandbox/FR-318/S2"
    test "a build that fails leaves no set and no marker", ctx do
      File.write!(Path.join(ctx.tmp_dir, "fail-build"), "")

      assert {output, 1} = build(ctx)

      assert output =~ "did not build"
      refute File.exists?(ctx.dest)
      assert Path.wildcard(Path.join(ctx.tmp_dir, "set.*/.complete")) == []
    end
  end

  defp build(ctx) do
    script =
      Application.app_dir(
        :lagrange_hosting,
        "priv/ansible/roles/sandbox_prewarm/files/prewarm-build.sh"
      )

    System.cmd("bash", [script], env: ctx.env, stderr_to_stdout: true)
  end

  defp stub(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, body)
    File.chmod!(path, 0o755)
  end

  defp sh!(dir, script), do: assert({_output, 0} = sh(dir, script))

  defp sh(dir, script), do: System.cmd("sh", ["-c", script], cd: dir, stderr_to_stdout: true)
end
