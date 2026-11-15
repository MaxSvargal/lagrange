defmodule Gatehouse.LaneReportTest do
  @moduledoc """
  A lane's hand-back report lives under the worktree's own git directory
  and keeps the notes the agent writes as it goes (`coding-loop/FR-153`).
  The fixture is a `main` checkout and a linked `lane/c` worktree.
  """
  use ExUnit.Case, async: true

  # protects: coding-loop/FR-153 (the report's place outside git, and notes that survive a refused call)

  import ExUnit.CaptureIO

  alias Gatehouse.{Handback, LaneReport}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    main = Path.join(dir, "main")
    File.mkdir_p!(Path.join(main, "lib"))
    File.write!(Path.join(main, ".gitignore"), "_build/\ndeps\n")
    File.write!(Path.join(main, "lib/a.ex"), "defmodule A, do: nil\n")
    git!(main, ["init", "-q", "-b", "main"])
    git!(main, ["config", "user.name", "t"])
    git!(main, ["config", "user.email", "t@t"])
    record!(main, "base")

    lane = Path.join(dir, "lanes/c")
    git!(main, ["worktree", "add", "-q", "-b", "lane/c", lane])
    File.write!(Path.join(lane, "lib/b.ex"), "defmodule B, do: nil\n")
    record!(lane, "add b")

    {:ok, main: main, lane: lane}
  end

  @tag scenario: "coding-loop/FR-153/S2"
  test "coding-loop/FR-153/S2 notes read back in order with their kinds and times", ctx do
    capture_io(fn ->
      Mix.Tasks.Gatehouse.Lane.Note.run([
        "question",
        "Pin the count per machine? Recommended: yes",
        "--lane",
        ctx.lane
      ])

      Mix.Tasks.Gatehouse.Lane.Note.run([
        "decision",
        "slots from totals (design D2)",
        "--lane",
        ctx.lane
      ])
    end)

    report = LaneReport.read(ctx.lane)

    assert [
             %{"kind" => "question", "text" => "Pin the count per machine? Recommended: yes"} =
               first,
             %{"kind" => "decision", "text" => "slots from totals (design D2)"} = second
           ] = report["notes"]

    for note <- [first, second], do: assert({:ok, _, _} = DateTime.from_iso8601(note["at"]))

    assert report["head"] == git!(ctx.lane, ["rev-parse", "HEAD"])
    assert report["branch"] == "lane/c"
    assert report["lane"] == "c"

    text = LaneReport.describe(report)

    [question, decision] =
      ~r/^  \S+ (?:question|decision): .+$/m |> Regex.scan(text) |> List.flatten()

    assert question =~ "question: Pin the count per machine? Recommended: yes"
    assert decision =~ "decision: slots from totals (design D2)"
  end

  test "a write keeps the notes and recomputes the derived fields", ctx do
    assert {:ok, _} = LaneReport.note(ctx.lane, "blocker", "the host is down")
    File.write!(Path.join(ctx.lane, "lib/c.ex"), "defmodule C, do: nil\n")
    record!(ctx.lane, "add c")
    head = git!(ctx.lane, ["rev-parse", "HEAD"])

    assert {:ok, report} = LaneReport.write(ctx.lane, %{"tasks" => %{"head" => "old"}})
    assert [%{"kind" => "blocker"}] = report["notes"]
    assert report["head"] == head
    assert Enum.map(report["commits"], & &1["subject"]) == ["add c", "add b"]
    assert report["tasks"] == %{"head" => "old"}
    assert LaneReport.read(ctx.lane) == report
  end

  test "a note of an unknown kind is refused and writes nothing", ctx do
    assert {:error, message} = LaneReport.note(ctx.lane, "idea", "x")
    assert message =~ "decision, question, base-finding, blocker"
    refute File.exists?(LaneReport.path(ctx.lane))
  end

  @tag scenario: "coding-loop/FR-153/S4"
  test "coding-loop/FR-153/S4 the report stays outside git and the hand-back does not refuse",
       ctx do
    assert {:ok, _} = LaneReport.note(ctx.lane, "decision", "kept the base")
    assert {:ok, _} = LaneReport.write(ctx.lane)

    path = LaneReport.path(ctx.lane)
    assert File.regular?(path)
    git_dir = Path.expand(git!(ctx.lane, ["rev-parse", "--git-dir"]), ctx.lane)
    assert String.starts_with?(path, git_dir <> "/")
    refute String.starts_with?(path, ctx.lane <> "/")
    assert git!(ctx.lane, ["status", "--porcelain", "--untracked-files=all"]) == ""

    capture_io(fn ->
      assert {:ok, _} =
               Handback.run(ctx.lane,
                 base: "main",
                 command: ["true"],
                 repeat: fn _, _, _ -> :ok end
               )
    end)
  end

  defp record!(dir, message) do
    git!(dir, ["add", "-A"])
    git!(dir, ["commit", "-qm", message])
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end
end
