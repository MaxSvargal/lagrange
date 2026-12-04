defmodule Lagrange.Loop.PoolFilesTest do
  # protects: coding-loop/FR-514 a turn as a pool user leaves its files to
  # the loop group; a worktree removal repeats what it cannot remove as the
  # path's owner and leaves no `.removed-*`; a path neither can remove is
  # named in status with its owner and the removal fails.
  use Lagrange.Loop.Case,
    async: false,
    reason: "status reads every open inbox item of the repository"

  alias Lagrange.Loop.Agent.Cli
  alias Lagrange.Loop.{Gc, PoolFiles}

  defp request(cwd),
    do: %{
      prompt: "p",
      system: "s",
      settings: "{}",
      cwd: cwd,
      model: [model: "haiku"],
      resume: nil,
      schema: %{},
      env: [],
      on_call: fn _, _ -> :cont end,
      as: "dev2"
    }

  defp mode(path), do: Bitwise.band(File.stat!(path).mode, 0o777)

  # A scripted `lagrange-as`, run without sudo: it records the user and the
  # arguments, then runs the command as this account; `refuse` makes it fail.
  defp helper!(dir, refuse \\ false) do
    seen = Path.join(dir, "helper-seen")
    helper = Path.join(dir, "lagrange-as")

    File.write!(helper, """
    #!/bin/sh
    echo "$*" >> "#{seen}"
    #{if refuse, do: "exit 1", else: ""}
    user=$1
    shift
    for last; do :; done
    chmod -R u+w "$(dirname "$last")" 2>/dev/null
    exec "$@"
    """)

    File.chmod!(helper, 0o755)
    {helper, seen}
  end

  # A worktree of a fresh repository holding a directory this account
  # cannot delete from, as a pool user's killed turn leaves it.
  defp stuck_worktree!(dir) do
    root = repo!(dir, %{})
    wt = Path.join(dir, "worktrees/lane")
    git!(root, ["worktree", "add", "-q", "-b", "lane", wt])
    closed = Path.join(wt, "_build/as-dev2")
    File.mkdir_p!(closed)
    File.write!(Path.join(closed, "manifest"), "x")
    File.chmod!(closed, 0o555)
    on_exit(fn -> File.chmod(closed, 0o755) end)
    {root, wt, Path.join(closed, "manifest")}
  end

  @tag scenario: "coding-loop/FR-514/S1"
  test "a turn as a pool user opens a closed directory to the loop group", %{dir: dir} do
    work = Path.join(dir, "work")
    File.mkdir_p!(work)
    sudo = Path.join(dir, "sudo")
    seen = Path.join(dir, "seen")
    cli = Path.join(dir, "claude")
    File.write!(sudo, "#!/bin/sh\necho \"$3\" > \"#{seen}\"\nshift 3\nexec \"$@\"\n")

    File.write!(cli, """
    #!/bin/sh
    mkdir closed
    chmod 0755 closed
    echo '{"type":"result","session_id":"s1","result":"done","structured_output":{}}'
    """)

    for exe <- [sudo, cli], do: File.chmod!(exe, 0o755)

    assert {:ok, _} = Cli.turn(request(work), executable: cli, sudo: sudo)

    closed = Path.join(work, "closed")
    assert File.read!(seen) == "dev2\n"
    assert Bitwise.band(mode(closed), 0o070) == 0o070
    assert File.stat!(closed).gid == File.stat!(work).gid
  end

  @tag scenario: "coding-loop/FR-514/S2"
  test "a worktree a killed turn left is removed as the path's owner", %{dir: dir} do
    {root, wt, manifest} = stuck_worktree!(dir)
    {helper, seen} = helper!(dir)

    assert :ok =
             PoolFiles.remove(root, wt,
               accounts: ["dev2"],
               helper: helper,
               sudo: nil,
               owner_of: fn _ -> "dev2" end
             )

    refute File.exists?(wt)
    assert dir |> Path.join("worktrees") |> File.ls!() |> Enum.filter(&(&1 =~ ".removed-")) == []
    assert File.read!(seen) =~ "dev2 rm -rf -- #{manifest}"
    assert PoolFiles.lines(root) == ""
  end

  @tag scenario: "coding-loop/FR-514/S3"
  test "a path its owner cannot remove either is named in status and fails the removal",
       %{dir: dir} do
    {root, wt, manifest} = stuck_worktree!(dir)
    {helper, _seen} = helper!(dir, true)

    cfg = [accounts: ["dev2"], helper: helper, sudo: nil, owner_of: fn _ -> "dev2" end]

    assert {:error, [{^manifest, "dev2"}]} = PoolFiles.remove(root, wt, cfg)
    assert File.exists?(wt)
    assert PoolFiles.lines(root) =~ "#{manifest} (owner dev2)"
    assert Lagrange.Loop.Status.report(root) =~ "Not removable: worktree #{wt} kept"

    assert %{failed: [{^wt, [{^manifest, "dev2"}]}]} = Gc.apply(root, [{:worktree, wt}], cfg)
  end
end
