defmodule Lagrange.Hosting.SandboxPrewarmBuildTest do
  @moduledoc "The prewarm build bakes the `prod` dependencies too (`sandbox/FR-1557`)."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag scenario: "sandbox/FR-1557/S1"

  setup %{tmp_dir: tmp} do
    bin = Path.join(tmp, "stubs")
    File.mkdir_p!(bin)

    stub(bin, "bwrap", """
    #!/bin/sh
    while [ "$1" != "--bind" ]; do shift; done
    stage=$2
    while [ "$1" != "--" ]; do shift; done
    shift
    cd "$stage" && MIX_ENV=dev exec "$@"
    """)

    stub(bin, "mix", """
    #!/bin/sh
    echo "MIX_ENV=$MIX_ENV $*" >>#{tmp}/mix-calls
    [ "$1" = deps.compile ] &&
      mkdir -p "_build/$MIX_ENV/lib/foo/ebin" "_build/$MIX_ENV/lib/lagrange_sandbox_prewarm"
    exit 0
    """)

    for owner <- ~w(chown chmod), do: stub(bin, owner, "#!/bin/sh\nexit 0\n")

    env = [
      {"PATH", bin <> ":" <> System.get_env("PATH")},
      {"MIX_EXS_BASE64", Base.encode64("defmodule P.MixProject do end\n")},
      {"MIX_LOCK_BASE64", Base.encode64(~s(%{"foo": {}}\n))},
      {"ERLANG", tmp},
      {"ELIXIR", tmp},
      {"DEST", Path.join(tmp, "set")},
      {"INPUTS", "inputs"}
    ]

    %{env: env, dest: Path.join(tmp, "set")}
  end

  @tag subject: "sandbox/FR-1557/S1"
  test "the build compiles the deps for prod and stages _build/prod", ctx do
    assert {_output, 0} = build(ctx)

    calls = ctx.tmp_dir |> Path.join("mix-calls") |> File.read!() |> String.split("\n")
    assert "MIX_ENV=prod deps.compile" in calls
    assert "MIX_ENV=dev deps.compile" in calls
    assert "MIX_ENV=test deps.compile" in calls

    for env <- ~w(dev test prod) do
      assert File.dir?(Path.join(ctx.dest, "_build/#{env}/lib/foo/ebin"))
      refute File.exists?(Path.join(ctx.dest, "_build/#{env}/lib/lagrange_sandbox_prewarm"))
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
end
