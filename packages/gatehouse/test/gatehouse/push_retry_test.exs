defmodule Gatehouse.PushRetryTest do
  @moduledoc "`verification/FR-1166` S1 and S2: a push rejected because main moved rebases and pushes again."
  use ExUnit.Case, async: true

  alias Gatehouse.{GitFixture, Push}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    seed = Path.join(dir, "seed")
    File.mkdir_p!(seed)
    GitFixture.repo!(seed, %{"a.txt" => "a\n", "b.txt" => "b\n"})

    remote = Path.join(dir, "remote.git")
    GitFixture.git!(dir, ["clone", "-q", "--bare", seed, remote])

    work = clone!(dir, remote, "work")
    other = clone!(dir, remote, "other")
    log = Path.join(dir, "gate.log")
    hooks = Path.join(dir, "hooks")
    File.mkdir_p!(hooks)

    File.write!(Path.join(hooks, "pre-push"), """
    #!/bin/sh
    unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
    echo "gate $(git rev-parse HEAD^{tree})" >> "#{log}"
    if [ -f "#{dir}/move" ]; then
      rm "#{dir}/move"
      git -C "#{other}" push -q origin HEAD:refs/heads/main >/dev/null 2>&1
    fi
    exit 0
    """)

    File.chmod!(Path.join(hooks, "pre-push"), 0o755)
    GitFixture.git!(work, ["config", "core.hooksPath", hooks])
    GitFixture.git!(work, ["config", "user.name", "t"])
    GitFixture.git!(work, ["config", "user.email", "t@t"])

    {:ok, dir: dir, remote: remote, work: work, other: other, log: log}
  end

  defp clone!(dir, remote, name) do
    path = Path.join(dir, name)
    GitFixture.git!(dir, ["clone", "-q", remote, path])
    path
  end

  defp move_during_gate(dir, other, file, body) do
    GitFixture.put!(other, file, body)
    GitFixture.commit!(other, "other: #{file}")
    File.write!(Path.join(dir, "move"), "")
  end

  defp gate_runs(log), do: log |> File.read!() |> String.split("\n", trim: true)

  @tag scenario: "verification/FR-1166/S1"
  test "a push whose main moved during the gate is rebased, gated again and lands", ctx do
    GitFixture.put!(ctx.work, "a.txt", "a, mine\n")
    GitFixture.commit!(ctx.work, "mine: a")
    move_during_gate(ctx.dir, ctx.other, "b.txt", "b, theirs\n")

    assert {:ok, 2} = Push.run(ctx.work)

    landed = GitFixture.git!(ctx.remote, ["log", "--format=%s", "main"])
    assert String.split(landed, "\n", trim: true) == ["mine: a", "other: b.txt", "base"]
    assert [first, second] = gate_runs(ctx.log)
    assert first != second
  end

  @tag scenario: "verification/FR-1166/S2"
  test "a rebase that conflicts is aborted, the branch kept and the files named", ctx do
    GitFixture.put!(ctx.work, "a.txt", "a, mine\n")
    GitFixture.commit!(ctx.work, "mine: a")
    head = GitFixture.git!(ctx.work, ["rev-parse", "HEAD"])
    move_during_gate(ctx.dir, ctx.other, "a.txt", "a, theirs\n")

    assert {:error, message} = Push.run(ctx.work)

    assert message =~ "conflicts in a.txt"
    assert GitFixture.git!(ctx.work, ["rev-parse", "HEAD"]) == head
    assert GitFixture.git!(ctx.work, ["status", "--porcelain"]) == ""
    assert GitFixture.git!(ctx.work, ["symbolic-ref", "--short", "HEAD"]) == "main\n"
    assert GitFixture.git!(ctx.remote, ["log", "-1", "--format=%s", "main"]) == "other: a.txt\n"
  end

  test "a push that fails for another reason is not retried", ctx do
    File.write!(Path.join([ctx.dir, "hooks", "pre-push"]), "#!/bin/sh\nexit 1\n")
    GitFixture.put!(ctx.work, "a.txt", "a, mine\n")
    GitFixture.commit!(ctx.work, "mine: a")

    assert {:error, message} = Push.run(ctx.work)
    assert message =~ "not because origin/main moved"
  end

  test "it stops after the last attempt while main keeps moving", ctx do
    GitFixture.put!(ctx.work, "a.txt", "a, mine\n")
    GitFixture.commit!(ctx.work, "mine: a")
    move_during_gate(ctx.dir, ctx.other, "b.txt", "b, theirs\n")

    assert {:error, message} = Push.run(ctx.work, attempts: 1)
    assert message =~ "moved on each of 1 attempts"
  end
end
