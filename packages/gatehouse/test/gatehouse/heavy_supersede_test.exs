defmodule Gatehouse.HeavySupersedeTest do
  # Sync: each test holds a loopback port block it found by closing a probe.
  use ExUnit.Case, async: false

  import Gatehouse.HeavyQueueFixture

  # protects: testing/FR-1325, `enqueue --supersede` cancels the queued or running run of the same command in the same worktree or on the same branch but main, and nothing else

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  # The same queue from another worktree: its own root, so tickets record another `root`.
  defp heavy_at(context, name, args) do
    root = Path.join(context.dir, name)
    File.mkdir_p!(root)

    script = """
    Application.ensure_all_started(:mix)
    Gatehouse.Config.put_override(:root, #{inspect(root)})
    Mix.Tasks.Gatehouse.Heavy.run(#{inspect(args)})
    """

    System.cmd(
      "elixir",
      Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)]) ++ ["-e", script],
      cd: context.dir,
      env: context.env,
      stderr_to_stdout: true
    )
  end

  defp enqueue_at(context, root, name, flags) do
    command = ["--", "/bin/bash", "-c", script(context, name)]
    {output, 0} = heavy_at(context, root, ["enqueue"] ++ flags ++ command)
    output |> String.split("\n", trim: true) |> List.last() |> String.trim()
  end

  defp log(context, id), do: context.queue |> Path.join("#{id}.log") |> File.read!()

  @tag scenario: "testing/FR-1325/S1"
  test "a running run of the same worktree is superseded and the new run is admitted", %{
    tmp_dir: dir
  } do
    context = queue(dir)
    old = enqueue(context, "P")
    _socket = assert_started("P")
    pid = command_pid(context, "P")

    new = enqueue(context, "P", [], ["--supersede"])
    assert_started("P")

    ended = ticket(context, old)
    assert ended["state"] == "ended"
    assert ended["exit"] == 130
    assert String.trim_trailing(log(context, old)) =~ ~r/superseded by #{new}\z/

    assert {_, 0} =
             System.cmd("sh", [
               "-c",
               "! kill -0 #{pid} 2>/dev/null || ps -o stat= -p #{pid} | grep -q Z"
             ])

    assert ticket(context, new)["state"] == "running"
  end

  @tag scenario: "testing/FR-1325/S2"
  test "a queued run of the same branch in another worktree is ended with the new id", %{
    tmp_dir: dir
  } do
    context = queue(dir)
    _holder = enqueue(context, "X")
    _socket = assert_started("X")
    old = enqueue_at(context, "one", "A", ["--branch", "lane/x"])

    new = enqueue_at(context, "two", "A", ["--supersede", "--branch", "lane/x"])

    assert ticket(context, old)["state"] == "ended"
    assert ticket(context, old)["exit"] == 130
    assert log(context, old) =~ "superseded by #{new}"
  end

  @tag scenario: "testing/FR-1325/S3"
  test "another command and a run of main are untouched", %{tmp_dir: dir} do
    context = queue(dir, 3)
    other = enqueue(context, "T")
    _t = assert_started("T")
    main = enqueue(context, "P", [], ["--branch", "main"])
    _p = assert_started("P")

    _new = enqueue(context, "P", [], ["--supersede", "--branch", "main"])
    assert_started("P")

    assert ticket(context, other)["state"] == "running"
    assert ticket(context, main)["state"] == "running"
  end

  @tag scenario: "testing/FR-1325/S4"
  test "without the flag the running run is untouched and the new run waits", %{tmp_dir: dir} do
    context = queue(dir)
    old = enqueue(context, "P")
    _socket = assert_started("P")

    new = enqueue(context, "P")
    refute_started()

    assert ticket(context, old)["state"] == "running"
    assert ticket(context, new)["state"] == "queued"
  end

  @tag scenario: "testing/FR-1325/S5"
  test "a run of another worktree and branch is untouched", %{tmp_dir: dir} do
    context = queue(dir, 2)
    old = enqueue_at(context, "one", "P", ["--branch", "lane/x"])
    _socket = assert_started("P")

    _new = enqueue_at(context, "two", "P", ["--supersede", "--branch", "lane/y"])
    assert_started("P")

    assert ticket(context, old)["state"] == "running"
  end
end
