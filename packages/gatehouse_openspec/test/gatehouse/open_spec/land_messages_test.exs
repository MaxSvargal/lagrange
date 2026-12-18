defmodule Gatehouse.OpenSpec.LandMessagesTest do
  # protects: verification/FR-1426 the land queue refuses a lane whose commit messages hold Cyrillic, before its finish gate
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Land

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # Built from code points so this file holds no Cyrillic.
  @russian <<0x041F::utf8, 0x0440::utf8, 0x0438::utf8, 0x0432::utf8, 0x0435::utf8, 0x0442::utf8>>

  setup %{tmp_dir: dir} do
    main = Path.join(dir, "repo")
    put(main, "README.md", "fixture\n")
    put(main, ".gatehouse.exs", inspect(text: [cyrillic: :forbid]))
    git_init(main)
    commit(main, "Old " <> @russian)

    path = Path.join([dir, "wt", "a"])
    git(main, ["worktree", "add", "-q", "-b", "lane/a", path, "main"])
    {:ok, main: main, lane: path}
  end

  defp head(path) do
    {out, 0} = System.cmd("git", ~w(rev-parse HEAD), cd: path)
    String.trim(out)
  end

  defp gates do
    {:ok, log} = Agent.start_link(fn -> [] end)
    {log, fn step, _entry, _lane -> Agent.update(log, &[step | &1]) end}
  end

  @tag scenario: "verification/FR-1426/S5"
  test "a lane with a fixup holding Cyrillic fails at messages with the sha, the gate never runs",
       ctx do
    put(ctx.lane, "a.txt", "a\n")
    commit(ctx.lane, "Add a")
    put(ctx.lane, "b.txt", "b\n")
    commit(ctx.lane, "fixup! Add a " <> @russian)
    bad = head(ctx.lane)

    assert {:ok, _} = Land.enqueue(ctx.lane, "lane/a", change: "a")
    {log, seam} = gates()

    assert {:error, [%{"outcome" => "failed", "step" => "messages", "finding" => finding}]} =
             Land.run(ctx.main, steps: seam)

    assert finding =~ bad
    assert finding =~ "line 1"
    refute finding =~ @russian
    assert Agent.get(log, & &1) == []
    {out, 0} = System.cmd("git", ~w(log --merges --format=%s main), cd: ctx.main)
    assert out == ""
  end

  @tag scenario: "verification/FR-1426/S6"
  test "English messages land and the old Cyrillic history is not judged", ctx do
    put(ctx.lane, "a.txt", "a\n")
    commit(ctx.lane, "Add a")

    assert {:ok, _} = Land.enqueue(ctx.lane, "lane/a", change: "a")
    {_log, seam} = gates()
    assert {:ok, [%{"outcome" => "landed"}]} = Land.run(ctx.main, steps: seam)
  end
end
