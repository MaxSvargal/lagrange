defmodule Gatehouse.OpenSpec.ClaudePluginCommitDirTest do
  @moduledoc """
  The plugin's commit hook grades the checkout each `git ... commit`
  commits in, read from its `-C` options, not the session's `cwd`
  (`verification/FR-1050`). The fixture checkouts live under the system
  temp directory, so no `.gatehouse.exs` above them gates them by
  accident. `mix` is a stub gate that fails, naming the checkout it ran in.
  """
  use ExUnit.Case, async: true

  # protects: verification/FR-1050

  @script Path.expand("../priv/claude_plugin/scripts/precommit.sh", __DIR__)

  setup do
    dir =
      Path.join(
        System.tmp_dir!(),
        "commit-dir-#{System.pid()}-#{System.unique_integer([:positive])}"
      )

    on_exit(fn -> File.rm_rf!(dir) end)
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "mix"), """
    #!/usr/bin/env bash
    printf '%s\\n' "$PWD" >> "#{dir}/mix.log"
    [ -f "$PWD/.pass" ] && exit 0
    printf 'gate of %s: lib/broken.ex is not formatted\\n' "$PWD"
    exit 1
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)
    {:ok, dir: dir, bin: bin, log: Path.join(dir, "mix.log")}
  end

  defp gated!(path) do
    File.mkdir_p!(path)
    File.write!(Path.join(path, ".gatehouse.exs"), "[]\n")
    path
  end

  defp passing!(path) do
    gated!(path)
    File.write!(Path.join(path, ".pass"), "")
    path
  end

  defp plain!(path) do
    File.mkdir_p!(path)
    path
  end

  defp hook(ctx, command, cwd) do
    input = Path.join(ctx.dir, "input.json")
    File.write!(input, JSON.encode!(%{tool_input: %{command: command}, cwd: cwd}))

    System.cmd("bash", ["-c", ~s("$0" < "$1"), @script, input],
      env: [{"PATH", ctx.bin <> ":" <> System.get_env("PATH")}, {"W", nil}, {"UNSET_DIR", nil}],
      stderr_to_stdout: true
    )
  end

  defp graded(ctx) do
    case File.read(ctx.log) do
      {:ok, text} -> text |> String.split("\n", trim: true) |> Enum.uniq()
      {:error, _} -> []
    end
  end

  @tag scenario: "verification/FR-1050/S1"
  test "verification/FR-1050/S1 a commit into another checkout is graded there", ctx do
    session = plain!(Path.join(ctx.dir, "session"))
    w = gated!(Path.join(ctx.dir, "w"))

    assert {out, 2} = hook(ctx, "git -C #{w} commit -m x", session)
    assert out =~ "gate of #{w}: lib/broken.ex is not formatted"
    assert graded(ctx) == [w]
  end

  @tag scenario: "verification/FR-1050/S2"
  test "verification/FR-1050/S2 the session's checkout is not graded for another's commit",
       ctx do
    a = gated!(Path.join(ctx.dir, "a"))
    u = plain!(Path.join(ctx.dir, "u"))

    assert {_, 0} = hook(ctx, "git -C #{u} commit -m x", a)
    assert graded(ctx) == []
  end

  @tag scenario: "verification/FR-1050/S3"
  test "verification/FR-1050/S3 chained -C options apply in order", ctx do
    r = plain!(Path.join(ctx.dir, "r"))
    w = gated!(Path.join(r, "w"))
    session = plain!(Path.join(ctx.dir, "session"))

    assert {out, 2} = hook(ctx, "git -C #{r} -C w commit -m x", session)
    assert out =~ "gate of #{w}:"
    assert graded(ctx) == [w]
  end

  test "a commit with no -C is graded in the session's cwd", ctx do
    a = gated!(Path.join(ctx.dir, "a"))

    assert {_, 2} = hook(ctx, "git add -A && git commit -qm x", a)
    assert graded(ctx) == [a]
  end

  test "only the git invocation that commits counts", ctx do
    session = gated!(Path.join(ctx.dir, "session"))
    x = gated!(Path.join(ctx.dir, "x"))

    assert {_, 2} = hook(ctx, "git -C #{x} log -1 && git commit -m x", session)
    assert graded(ctx) == [session]
  end

  test "two commits grade both checkouts", ctx do
    session = plain!(Path.join(ctx.dir, "session"))
    a = gated!(Path.join(ctx.dir, "a"))
    b = gated!(Path.join(ctx.dir, "b"))

    assert {_, 2} = hook(ctx, ~s(git -C "#{a}" commit -m "a; b" ; git -C #{b} commit), session)
    assert Enum.sort(graded(ctx)) == Enum.sort([a, b])
  end

  test "a quoted separator inside a message does not split the command", ctx do
    session = plain!(Path.join(ctx.dir, "session"))
    w = gated!(Path.join(ctx.dir, "w"))

    assert {_, 2} = hook(ctx, ~s(git -C '#{w}' commit -m "x && git -C /nowhere commit"), session)
    assert graded(ctx) == [w]
  end

  test "a relative -C with .. resolves to the checkout it names", ctx do
    session = plain!(Path.join(ctx.dir, "session"))
    w = gated!(Path.join(ctx.dir, "w"))

    assert {_, 2} = hook(ctx, "git -C ../w commit -m x", session)
    assert graded(ctx) == [w]
  end

  @tag scenario: "verification/FR-1050/S4"
  test "verification/FR-1050/S4 a cd earlier in the command moves the commit", ctx do
    a = gated!(Path.join(ctx.dir, "a"))
    k = passing!(Path.join(ctx.dir, "k"))

    assert {_, 0} = hook(ctx, "cd #{k} && git commit -m x", a)
    assert graded(ctx) == [k]
  end

  test "a cd inside a subshell does not move a later commit", ctx do
    a = gated!(Path.join(ctx.dir, "a"))
    k = passing!(Path.join(ctx.dir, "k"))

    assert {_, 2} = hook(ctx, "(cd #{k} && mix test) && git commit -m x", a)
    assert graded(ctx) == [a]
  end

  test "a relative cd resolves from the session's cwd", ctx do
    session = plain!(Path.join(ctx.dir, "session"))
    k = passing!(Path.join(ctx.dir, "k"))

    assert {_, 0} = hook(ctx, "cd ../k; git -C . commit -m x", session)
    assert graded(ctx) == [k]
  end

  @tag scenario: "verification/FR-1050/S5"
  test "verification/FR-1050/S5 a variable assigned in the command is expanded", ctx do
    a = gated!(Path.join(ctx.dir, "a"))
    k = passing!(Path.join(ctx.dir, "k"))

    assert {_, 0} = hook(ctx, ~s(W=#{k}; git -C "$W" commit -m x), a)
    assert {_, 0} = hook(ctx, ~s(export W=#{k} && git -C "${W}" commit -m x), a)
    assert {_, 0} = hook(ctx, ~s(W=#{k}; cd $W && git commit -m x), a)
    assert graded(ctx) == [k]
  end

  test "HOME expands from the hook's environment", ctx do
    a = gated!(Path.join(ctx.dir, "a"))
    k = passing!(Path.join(ctx.dir, "k"))
    input = Path.join(ctx.dir, "input.json")

    File.write!(
      input,
      JSON.encode!(%{tool_input: %{command: ~s(git -C "$HOME/k" commit -m x)}, cwd: a})
    )

    assert {_, 0} =
             System.cmd("bash", ["-c", ~s("$0" < "$1"), @script, input],
               env: [{"PATH", ctx.bin <> ":" <> System.get_env("PATH")}, {"HOME", ctx.dir}],
               stderr_to_stdout: true
             )

    assert graded(ctx) == [k]
  end

  @tag scenario: "verification/FR-1050/S6"
  test "verification/FR-1050/S6 a path the hook cannot expand is refused", ctx do
    a = passing!(Path.join(ctx.dir, "a"))

    for path <- ["$UNSET_DIR", "$(pwd)", "`pwd`"] do
      assert {out, 2} = hook(ctx, ~s(git -C "#{path}" commit -m x), a)
      assert out =~ path
      assert out =~ "git -C <absolute path> commit"
    end

    assert {out, 2} = hook(ctx, "git -C $(pwd) commit -m x", a)
    assert out =~ "$(pwd)"
    assert graded(ctx) == []
  end

  test "a single-quoted dollar is a literal path, not a variable", ctx do
    session = plain!(Path.join(ctx.dir, "session"))
    w = gated!(Path.join(ctx.dir, "$W"))

    assert {_, 2} = hook(ctx, "W=/nowhere; cd #{ctx.dir} && git -C '$W' commit -m x", session)
    assert graded(ctx) == [w]
  end
end
