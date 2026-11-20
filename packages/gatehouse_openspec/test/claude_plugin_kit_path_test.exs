defmodule Gatehouse.OpenSpec.ClaudePluginKitPathTest do
  @moduledoc """
  A checkout names its own kit checkout in `lagrange-path` in its own git
  directory, and the plugin's hooks run `mix` there with it as
  `LAGRANGE_PATH` (`verification/FR-1300`). The fixture is a repository V
  with a linked worktree W in the test's own directory; the `mix` stub
  logs each call's checkout, `LAGRANGE_PATH` and first argument.
  """
  use ExUnit.Case, async: true

  # protects: verification/FR-1300

  @scripts Path.expand("../priv/claude_plugin/scripts", __DIR__)

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "mix"), """
    #!/usr/bin/env bash
    printf '%s %s %s\\n' "$(basename "$PWD")" "${LAGRANGE_PATH:-none}" "$1" >> "#{dir}/mix.log"
    exit 0
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)

    v = Path.join(dir, "v")
    File.mkdir_p!(v)
    File.write!(Path.join(v, ".gatehouse.exs"), "[]\n")
    File.write!(Path.join(v, "mix.lock"), "%{}\n")
    File.write!(Path.join(v, ".gitignore"), "deps/\n_build/\n")
    git(v, ["init", "-b", "main", "-q"])
    git(v, ["add", "-A"])
    git(v, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "init"])
    w = Path.join(dir, "w")
    git(v, ["worktree", "add", "-q", w])

    kit_a = Path.join(dir, "kit_a")
    kit_b = Path.join(dir, "kit_b")
    File.mkdir_p!(kit_a)
    File.mkdir_p!(kit_b)
    session = Path.join(dir, "session")
    File.mkdir_p!(session)

    {:ok,
     dir: dir,
     bin: bin,
     v: v,
     w: w,
     kit_a: kit_a,
     kit_b: kit_b,
     session: session,
     log: Path.join(dir, "mix.log")}
  end

  defp git(dir, args) do
    {out, status} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    assert status == 0, out
    String.trim(out)
  end

  defp kit_file!(checkout, text) do
    file =
      Path.join(
        git(checkout, ["rev-parse", "--path-format=absolute", "--git-dir"]),
        "lagrange-path"
      )

    File.write!(file, text)
    file
  end

  defp run(ctx, script, input, env \\ []) do
    file = Path.join(ctx.dir, "input.json")
    File.write!(file, JSON.encode!(input))

    System.cmd("bash", ["-c", ~s("$0" < "$1"), Path.join(@scripts, script), file],
      env:
        [
          {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
          {"LAGRANGE_PATH", ctx.kit_a},
          {"CLAUDE_PROJECT_DIR", nil},
          {"MIX_DEPS_PATH", nil},
          {"MIX_BUILD_PATH", nil}
        ] ++ env,
      stderr_to_stdout: true
    )
  end

  defp logged(ctx) do
    case File.read(ctx.log) do
      {:ok, text} -> text |> String.split("\n", trim: true) |> Enum.map(&String.split/1)
      {:error, _} -> []
    end
  end

  @tag scenario: "verification/FR-1300/S1"
  test "verification/FR-1300/S1 each checkout runs its gate with its own kit", ctx do
    kit_file!(ctx.w, ctx.kit_b <> "\n")

    for checkout <- [ctx.w, ctx.v] do
      input = %{tool_input: %{command: ~s(git -C "#{checkout}" commit -m x)}, cwd: ctx.session}
      assert {_, 0} = run(ctx, "precommit.sh", input)
    end

    kits = for [checkout, kit, _] <- logged(ctx), uniq: true, do: {checkout, kit}
    assert Enum.sort(kits) == [{"v", ctx.kit_a}, {"w", ctx.kit_b}]
  end

  @tag scenario: "verification/FR-1300/S2"
  test "verification/FR-1300/S2 the session gets the kit of its worktree", ctx do
    kit_file!(ctx.w, ctx.kit_b <> "\n")
    env_file = Path.join(ctx.dir, "claude.env")

    assert {_, 0} =
             run(ctx, "session-start.sh", %{hook_event_name: "SessionStart", cwd: ctx.w}, [
               {"CLAUDE_ENV_FILE", env_file}
             ])

    assert File.read!(env_file) =~ "export LAGRANGE_PATH=#{ctx.kit_b}\n"
    steps = for [_, kit, step] <- logged(ctx), do: {step, kit}
    assert {"compile", ctx.kit_b} in steps
    assert Enum.uniq(for {_, kit} <- steps, do: kit) == [ctx.kit_b]
  end

  @tag scenario: "verification/FR-1300/S3"
  test "verification/FR-1300/S3 a stale file is ignored and named", ctx do
    missing = Path.join(ctx.dir, "no-such-kit")
    file = kit_file!(ctx.w, missing <> "\n")
    env_file = Path.join(ctx.dir, "claude.env")

    assert {out, 0} =
             run(ctx, "session-start.sh", %{hook_event_name: "SessionStart", cwd: ctx.w}, [
               {"CLAUDE_ENV_FILE", env_file}
             ])

    refute File.read(env_file) |> elem(1) |> to_string() =~ "LAGRANGE_PATH"
    assert Enum.uniq(for [_, kit, _] <- logged(ctx), do: kit) == [ctx.kit_a]
    text = JSON.decode!(out)["hookSpecificOutput"]["additionalContext"]
    assert text =~ file
    assert text =~ missing
  end

  test "the edit hooks format and test with the edited checkout's kit", ctx do
    kit_file!(ctx.w, ctx.kit_b <> "\n")
    file = Path.join(ctx.w, "lib/a.ex")
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, "defmodule A, do: nil\n")

    assert {_, 0} = run(ctx, "format-on-edit.sh", %{tool_input: %{file_path: file}})
    assert logged(ctx) == [["w", ctx.kit_b, "format"]]
  end
end
