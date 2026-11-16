defmodule Gatehouse.OpenSpec.ClaudePluginGateBaseTest do
  @moduledoc """
  The plugin's `gate_base` helper reads the base from the platform and from
  nothing else (`testing/FR-1216`): `GATEHOUSE_BASE` first, the `base:`
  setting of `.gatehouse.exs` next, `main` last, and a stale product variable
  never. `mix` is a stub that answers `gatehouse.base --ref` with
  `Gatehouse.Base.resolve/1` of the checkout it runs in.
  """
  use ExUnit.Case, async: true

  # protects: testing/FR-1216

  @lib Path.expand("../priv/claude_plugin/scripts/gate-lib.sh", __DIR__)

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    repo = Path.join(dir, "repo")
    File.mkdir_p!(bin)
    File.mkdir_p!(repo)

    paths = Enum.map_join(:code.get_path(), " ", &"-pa #{inspect(to_string(&1))}")

    File.write!(Path.join(bin, "mix"), """
    #!/usr/bin/env bash
    [ "$1 $2" = "gatehouse.base --ref" ] || exit 2
    exec elixir #{paths} -e 'IO.puts(elem(Gatehouse.Base.resolve(File.cwd!()), 0))'
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)
    {:ok, dir: dir, bin: bin, repo: repo}
  end

  defp gate_base(ctx, env) do
    env = env ++ [{"GATEHOUSE_BASE", ""}, {"PATH", ctx.bin <> ":" <> System.get_env("PATH")}]

    {out, 0} =
      System.cmd("bash", ["-c", ~s(source "#{@lib}"; gate_base "#{ctx.repo}")],
        env: Enum.uniq_by(env, &elem(&1, 0)),
        stderr_to_stdout: true
      )

    String.trim(out)
  end

  test "falls back to main with no setting and no override", ctx do
    assert gate_base(ctx, []) == "main"
  end

  test "reads the setting of .gatehouse.exs", ctx do
    File.write!(Path.join(ctx.repo, ".gatehouse.exs"), ~s([base: "trunk"]\n))
    assert gate_base(ctx, []) == "trunk"
  end

  test "lets GATEHOUSE_BASE win over the setting", ctx do
    File.write!(Path.join(ctx.repo, ".gatehouse.exs"), ~s([base: "trunk"]\n))
    assert gate_base(ctx, [{"GATEHOUSE_BASE", "release"}]) == "release"
  end

  test "ignores a stale product variable", ctx do
    File.write!(Path.join(ctx.repo, ".gatehouse.exs"), ~s([base: "main"]\n))
    assert gate_base(ctx, [{"RESHER_BASE_REF", "develop"}]) == "main"
  end

  test "prints nothing when the command fails", ctx do
    File.write!(Path.join(ctx.bin, "mix"), "#!/usr/bin/env bash\nexit 1\n")
    assert gate_base(ctx, []) == ""
  end
end
