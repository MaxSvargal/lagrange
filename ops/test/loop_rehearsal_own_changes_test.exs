defmodule Ops.LoopRehearsalOwnChangesTest do
  @moduledoc "The rehearsal step fails a lane only for its own changes; another change's stale record is a base note (`coding-loop/FR-390`)."
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  @lib "packages/lagrange_loop/lib"
  @runner @lib <> "/lagrange/loop/runner.ex"
  @others for n <- 1..12, do: "other-#{n}"

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end

  defp put!(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp commit!(dir, message) do
    git!(dir, ["add", "-A"])
    git!(dir, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", message])
  end

  defp record!(dir, name, tree),
    do:
      put!(
        dir,
        "openspec/changes/#{name}/rehearsal.txt",
        "cli: 1\nmodel: m\ntree: #{tree}\noutcome: converged\n"
      )

  # A base whose 12 open changes hold records of its lib tree, and a branch
  # `work` of change `c` that changes `runner.ex` in a commit naming `c`,
  # with `c`'s record of the new tree unless `own_current?` is false.
  defp lane!(dir, own_current?) do
    git!(dir, ["init", "-q", "-b", "main"])
    put!(dir, @runner, "defmodule Runner, do: nil\n")
    put!(dir, "openspec/changes/c/tasks.md", "- [ ] 1.1 Do\n")
    commit!(dir, "base")
    base_tree = Ops.LoopRehearsal.tree(dir)

    for name <- ["c" | @others] do
      put!(dir, "openspec/changes/#{name}/tasks.md", "- [ ] 1.1 Do\n")
      record!(dir, name, base_tree)
    end

    commit!(dir, "records")
    git!(dir, ["checkout", "-q", "-b", "work"])
    put!(dir, @runner, "defmodule Runner, do: :changed\n")
    if own_current?, do: record!(dir, "c", Ops.LoopRehearsal.tree(dir))
    put!(dir, "openspec/changes/c/tasks.md", "- [x] 1.1 Do\n")
    commit!(dir, "c 1.1: change the runner\n\nChange: c\nTask: 1.1")
    dir
  end

  # What `fun` printed through the Mix shell, the process shell or stdout.
  defp printed(fun) do
    {result, out} = ExUnit.CaptureIO.with_io(fun)
    {result, Enum.join([out | drain([])], "\n")}
  end

  defp drain(acc) do
    receive do
      {:mix_shell, :info, [message]} -> drain([message | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  @tag scenario: "coding-loop/FR-390/S1"
  test "another change's stale record is one base note, and the step passes", %{tmp_dir: dir} do
    lane!(dir, true)

    assert {:ok, report} = Ops.LoopRehearsal.judge(dir, base: "main", scope: :all)
    assert report.judged == 1
    note = report.base_note
    for name <- @others, do: assert(note =~ name)
    assert note =~ "12 other open changes"
    assert note =~ "mix lagrange.loop rehearse --stale"

    {outcome, out} = printed(fn -> Ops.LoopRehearsal.step(dir, ["--scope", "all"]) end)
    assert {:ok, _} = outcome
    assert [line] = out |> String.split("\n") |> Enum.filter(&(&1 =~ "base note"))
    assert line =~ "other-12"
  end

  @tag scenario: "coding-loop/FR-390/S2"
  test "the lane's own stale record still fails, naming it and not the others",
       %{tmp_dir: dir} do
    lane!(dir, false)

    assert {:error, text} = Ops.LoopRehearsal.judge(dir, base: "main", scope: :all)
    assert text =~ "mix lagrange.loop rehearse c"
    refute text =~ "other-"

    assert {:error, touched} = Ops.LoopRehearsal.judge(dir, base: "main", scope: :touched)
    assert touched =~ "mix lagrange.loop rehearse c"
    refute touched =~ "other-"
  end

  @tag scenario: "coding-loop/FR-390/S3"
  test "a base head with only stale records of open changes is not red", %{tmp_dir: dir} do
    lane!(dir, true)
    # `c` landed: the base moved to the branch's head, and a loop's branch
    # starts there while the base ref it judges against is the older one.
    git!(dir, ["branch", "-f", "landed", "work"])
    git!(dir, ["checkout", "-q", "-b", "loop/next", "landed"])

    for scope <- [:all, :touched] do
      assert {:ok, report} = Ops.LoopRehearsal.judge(dir, base: "main", scope: scope)
      assert report.base_note =~ "mix lagrange.loop rehearse --stale"
    end
  end
end
