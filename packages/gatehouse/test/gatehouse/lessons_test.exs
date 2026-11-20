defmodule Gatehouse.LessonsTest do
  use ExUnit.Case, async: true

  # guards: a gate row costing 0 minutes when the failed step ended inside the millisecond
  # its clock counts in, as lessons_test.exs:20 did in a hand-back's package_repeat

  alias Gatehouse.{Gates, Lessons, Result, Step}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    main = Path.join(dir, "main")
    File.mkdir_p!(Path.join(main, "openspec"))
    File.write!(Lessons.ledger(main), "")
    git!(main, ~w(init -b main -q))
    git!(main, ~w(add .))
    commit!(main, "a")

    %{main: main, cache: Path.join(dir, "cache"), dir: dir}
  end

  @tag subject: "verification/FR-1013/S1"
  test "a failed step appends one gate row naming the step and its first error line", ctx do
    fail(ctx.main, "format", "format failed:\n** (Mix) lib/a.ex:12 is not formatted", ctx)

    assert [row] = Lessons.read(Lessons.journal(ctx.main, dir: ctx.cache))

    assert %{source: "gate", requirement: "-", status: "open", cost: 1} = row
    assert row.signature == "format: ** (Mix) lib/a.ex:<n> is not formatted"
  end

  @tag subject: "verification/FR-1013/S1"
  test "a failed step that ended inside its clock's millisecond costs one minute", ctx do
    step = %Step{name: "format", run: & &1, fix: {:edit, "x"}}
    result = %Result{step: step, status: :failed, seconds: 0.0, message: "** (Mix) failed"}

    Lessons.record(ctx.main, [result], dir: ctx.cache, env: %{})

    assert [%{cost: 1}] = Lessons.read(Lessons.journal(ctx.main, dir: ctx.cache))
  end

  @tag subject: "verification/FR-1013/S2"
  test "an environment value, a key-shaped token and a temporary path are scrubbed", ctx do
    env = %{"DB_PASSWORD" => "hunter2-secret", "SHORT" => "abc"}

    line =
      "** (RuntimeError) login hunter2-secret sk-ant-api03-AbCdEf123456 at /tmp/x_1/a.ex abc"

    fail(ctx.main, "test", line, [env: env] ++ Map.to_list(ctx))

    [row] = Lessons.read(Lessons.journal(ctx.main, dir: ctx.cache))

    assert row.signature =~ "$DB_PASSWORD"
    assert row.signature =~ "<secret>"
    assert row.signature =~ "<tmp>"
    assert row.signature =~ " abc"
    refute row.signature =~ "hunter2"
    refute row.signature =~ "AbCdEf"
  end

  test "the scrub leaves a checkout path relative and a platform path under deps/lagrange" do
    root = "/home/u/shop"

    assert Lessons.scrub("#{root}/lib/a.ex:3 /x/y/deps/lagrange/packages/g.ex",
             root: root,
             env: %{}
           ) ==
             "lib/a.ex:<n> deps/lagrange/packages/g.ex"

    assert Lessons.scrub("at 0123abcd on localhost:4002 in\tx", env: %{}) ==
             "at <sha> on localhost:<port> in x"

    assert Lessons.scrub(String.duplicate("a ", 200), env: %{}) |> String.length() == 160
  end

  @tag subject: "verification/FR-1013/S3"
  test "two worktrees of one checkout share one journal", ctx do
    lane = Path.join(ctx.dir, "lane")
    git!(ctx.main, ["worktree", "add", "-q", lane])
    File.write!(Path.join(lane, "b.txt"), "b")
    git!(lane, ~w(add .))
    commit!(lane, "b")

    fail(ctx.main, "credo", "** (error) x", ctx)
    fail(lane, "credo", "** (error) x", ctx)

    assert Lessons.journal(ctx.main, dir: ctx.cache) == Lessons.journal(lane, dir: ctx.cache)
    assert [_, _] = Lessons.read(Lessons.journal(ctx.main, dir: ctx.cache))
  end

  @tag subject: "verification/FR-1013/S4"
  test "the same failure again on the same head appends no row", ctx do
    fail(ctx.main, "credo", "** (error) x", ctx)
    fail(ctx.main, "credo", "** (error) x", ctx)
    assert [_] = Lessons.read(Lessons.journal(ctx.main, dir: ctx.cache))

    File.write!(Path.join(ctx.main, "c.txt"), "c")
    git!(ctx.main, ~w(add .))
    commit!(ctx.main, "c")
    fail(ctx.main, "credo", "** (error) x", ctx)
    assert [_, _] = Lessons.read(Lessons.journal(ctx.main, dir: ctx.cache))
  end

  @tag subject: "verification/FR-1013/S5"
  test "a failed step leaves the tree clean", ctx do
    fail(ctx.main, "credo", "** (error) x", ctx)

    assert [_] = Lessons.read(Lessons.journal(ctx.main, dir: ctx.cache))
    assert {"", 0} = System.cmd("git", ~w(status --porcelain), cd: ctx.main)
  end

  @tag subject: "verification/FR-1013/S6"
  test "a repository without a ledger gets no row and no ledger", ctx do
    File.rm!(Lessons.ledger(ctx.main))

    fail(ctx.main, "credo", "** (error) x", ctx)

    refute File.exists?(Lessons.ledger(ctx.main))
    refute File.exists?(Lessons.journal(ctx.main, dir: ctx.cache))
  end

  @tag subject: "verification/FR-1016/S4"
  test "guarding two signatures appends two guarded rows naming their requirements", ctx do
    Lessons.guard(ctx.main, [{"a: x", "verification/FR-1"}, {"b: y", "verification/FR-2"}])

    assert [
             %{signature: "a: x", requirement: "verification/FR-1", status: "guarded"},
             %{signature: "b: y", requirement: "verification/FR-2", status: "guarded"}
           ] = Lessons.read(Lessons.ledger(ctx.main))
  end

  defp fail(root, name, message, opts) do
    step = %Step{name: name, run: fn _ -> Mix.raise(message) end, fix: {:edit, "x"}}
    results = Gates.run([step])
    Lessons.record(root, results, dir: opts[:cache], env: opts[:env] || %{})
  end

  defp commit!(dir, message),
    do: git!(dir, ["-c", "user.email=t@t", "-c", "user.name=t", "commit", "-q", "-m", message])

  defp git!(dir, args), do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
end
