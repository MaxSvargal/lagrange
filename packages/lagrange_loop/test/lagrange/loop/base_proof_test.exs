defmodule Lagrange.Loop.BaseProofTest do
  # protects: coding-loop/FR-260 one proof of a base commit per machine: a
  # preflight waits for the prover of its base and reads its verdict.
  use ExUnit.Case, async: true

  import Lagrange.Loop.Case, only: [repo!: 2, git!: 2]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir}, do: {:ok, dir: dir}

  alias Lagrange.Loop.{Config, Git, Preflight, TurnSlots}

  defp start(root, dir, base \\ "main") do
    %{
      root: root,
      changes: [],
      base: base,
      config: Config.load(root),
      env: %{},
      proofs: Path.join(dir, "proofs")
    }
  end

  defp opts(test, finish) do
    [
      validate: fn _root, _change -> :ok end,
      database: fn -> :ok end,
      prepare: false,
      poll: 10,
      waiting: fn line -> send(test, {:waiting, self(), line}) end,
      finish: finish
    ]
  end

  defp prover(root, dir) do
    test = self()

    finish = fn _dir ->
      send(test, {:proving, self()})

      receive do
        {:verdict, check} -> check
      end
    end

    task = Task.async(fn -> Preflight.run(start(root, dir), opts(test, finish)) end)
    assert_receive {:proving, pid}, 10_000
    {task, pid}
  end

  defp waiter(root, dir, base \\ "main") do
    test = self()

    finish = fn _dir ->
      send(test, :waiter_finish)
      %{passed: true, findings: []}
    end

    task = Task.async(fn -> Preflight.run(start(root, dir, base), opts(test, finish)) end)
    assert_receive {:waiting, _, line}, 10_000
    {task, line}
  end

  @tag scenario: "coding-loop/FR-260/S1"
  test "a base another loop is proving is waited for, not proved again", %{dir: dir} do
    root = repo!(dir, %{})
    {prover, pid} = prover(root, dir)
    {waiter, line} = waiter(root, dir)

    assert line =~ "is being proved by another loop's preflight"
    send(pid, {:verdict, %{passed: true, findings: []}})

    assert Task.await(prover, 10_000) == []
    assert Task.await(waiter, 10_000) == []
    refute_received :waiter_finish
  end

  @tag scenario: "coding-loop/FR-260/S3"
  test "a prover that died holds nothing", %{dir: dir} do
    root = repo!(dir, %{})
    sha = Git.commit(root, "main")
    path = Path.join([dir, "proofs", sha])
    test = self()

    {pid, ref} = spawn_monitor(fn -> send(test, {:held, TurnSlots.take_one(path)}) end)
    assert_receive {:held, ^path}
    assert_receive {:DOWN, ^ref, :process, ^pid, _}

    finish = fn _dir ->
      send(test, :base_finish)
      %{passed: true, findings: []}
    end

    assert Preflight.run(start(root, dir), opts(test, finish)) == []
    assert_received :base_finish
    refute File.exists?(path)
  end

  @tag scenario: "coding-loop/FR-260/S4"
  test "a green proof is recorded in the checkout's ledger", %{dir: dir} do
    root = repo!(dir, %{})
    sha = Git.commit(root, "main")
    refute Gatehouse.Gates.passed?("prepush", sha, root)

    {prover, pid} = prover(root, dir)
    send(pid, {:verdict, %{passed: true, findings: []}})

    assert Task.await(prover, 10_000) == []
    assert Gatehouse.Gates.passed?("prepush", sha, root)
  end

  @tag scenario: "coding-loop/FR-260/S4"
  test "a red proof reaches the loop that waited for it", %{dir: dir} do
    root = repo!(dir, %{})
    {prover, pid} = prover(root, dir)
    {waiter, _line} = waiter(root, dir)

    finding = %{file: "lib/old.ex", line: 1, message: "RED marker", fix: nil}
    send(pid, {:verdict, %{passed: false, findings: [finding]}})

    assert [reason] = Task.await(prover, 10_000)
    assert reason =~ "is red: the finish gate prepush fails"
    assert Task.await(waiter, 10_000) == [reason]
    refute_received :waiter_finish
  end

  defp mirrored(root, dir) do
    mirror = Path.join(dir, "mirror.git")
    git!(dir, ["init", "-q", "--bare", mirror])
    git!(root, ["push", "-q", mirror, "main"])
    git!(root, ["remote", "add", "origin", mirror])
    git!(root, ["fetch", "-q", "origin"])
    sha = Git.commit(root, "main")
    File.write!(Path.join(mirror, "lagrange-green-proving"), "#{sha}\t#{System.pid()}\n")
    {mirror, sha}
  end

  @tag scenario: "coding-loop/FR-260/S2"
  test "a base the green proof is proving waits for green", %{dir: dir} do
    root = repo!(dir, %{})
    {mirror, sha} = mirrored(root, dir)
    {waiter, line} = waiter(root, dir, "origin/main")

    assert line =~ "is being proved by the green proof"
    git!(dir, ["--git-dir", mirror, "update-ref", "refs/heads/green", sha])
    File.rm!(Path.join(mirror, "lagrange-green-proving"))

    assert Task.await(waiter, 10_000) == []
    refute_received :waiter_finish
  end

  @tag scenario: "coding-loop/FR-260/S2"
  test "a bare branch base finds the green proof through origin", %{dir: dir} do
    root = repo!(dir, %{})
    {mirror, sha} = mirrored(root, dir)
    {waiter, line} = waiter(root, dir, "main")

    assert line =~ "is being proved by the green proof"
    git!(dir, ["--git-dir", mirror, "update-ref", "refs/heads/green", sha])
    File.rm!(Path.join(mirror, "lagrange-green-proving"))

    assert Task.await(waiter, 10_000) == []
    refute_received :waiter_finish
  end

  @tag scenario: "coding-loop/FR-260/S2"
  test "a base the green proof failed is red with the marker's text", %{dir: dir} do
    root = repo!(dir, %{})
    {mirror, sha} = mirrored(root, dir)
    {waiter, _line} = waiter(root, dir, "origin/main")

    File.write!(Path.join(mirror, "lagrange-green-failed"), "#{sha}\t/x/prepush.log\n")
    File.rm!(Path.join(mirror, "lagrange-green-proving"))

    assert [reason] = Task.await(waiter, 10_000)
    assert reason =~ "#{String.slice(sha, 0, 8)} is red"
    assert reason =~ "/x/prepush.log"
    refute_received :waiter_finish
  end
end
