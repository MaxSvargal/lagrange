# protects: the seat registers each repository once, installs one idempotent daily LaunchAgent on macOS and none elsewhere, and the daily run prunes each registered repository without removing an unclean or unmerged worktree (testing/FR-1342)
defmodule Mix.Tasks.GatehouseSeatInstallTest do
  # Sync: it sets the gate root and the seat overrides.
  use ExUnit.Case, async: false

  alias Gatehouse.{Config, GitFixture, Seat, Worktrees.Prune}
  alias Mix.Tasks.Gatehouse.Seat.Install
  alias Mix.Tasks.Gatehouse.Seat.Prune, as: SeatPrune

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    {:ok, loaded} = Agent.start_link(fn -> false end)
    {:ok, calls} = Agent.start_link(fn -> [] end)
    home = Path.join(dir, "home")
    File.mkdir_p!(home)

    launchctl = fn args ->
      Agent.update(calls, &[args | &1])

      case args do
        ["print" | _] -> {"", if(Agent.get(loaded, & &1), do: 0, else: 113)}
        ["bootstrap" | _] -> Agent.update(loaded, fn _ -> true end) && {"", 0}
        _ -> {"", 0}
      end
    end

    seat = [home: home, os: :macos, mix: "/opt/mix", uid: 501, launchctl: launchctl]
    Config.put_override(:seat, seat)

    on_exit(fn ->
      Config.delete_override(:seat)
      Config.delete_override(:root)
    end)

    {:ok, dir: dir, home: home, seat: seat, calls: calls}
  end

  defp repo!(dir, name) do
    repo = Path.join(dir, name)
    File.mkdir_p!(repo)
    GitFixture.repo!(repo, %{"a.txt" => "a\n"})
    repo
  end

  defp output(acc \\ []) do
    receive do
      {:mix_shell, :info, [text]} -> output([text | acc])
    after
      0 -> acc |> Enum.reverse() |> Enum.join("\n")
    end
  end

  defp calls(agent), do: agent |> Agent.get(& &1) |> Enum.reverse()

  @tag scenario: "testing/FR-1342/S1"
  test "install registers the repository, writes the daily agent and loads it", ctx do
    repo = repo!(ctx.dir, "repo")
    Config.put_override(:root, repo)

    Install.run([])

    assert File.read!(Seat.registry()) == repo <> "\n"
    plist = File.read!(Seat.plist_path())
    assert plist =~ "<string>dev.lagrange.seat.prune</string>"
    assert plist =~ "<string>gatehouse.seat.prune</string>"
    assert plist =~ "<string>/opt/mix</string>"
    assert plist =~ "<key>Hour</key><integer>4</integer>"
    assert plist =~ Path.join(ctx.home, "Library/Logs/lagrange/seat-prune.log")
    assert plist =~ "<key>WorkingDirectory</key><string>#{repo}</string>"
    assert ["print", "bootstrap"] == calls(ctx.calls) |> Enum.map(&hd/1)
    assert ["bootstrap", "gui/501", Seat.plist_path()] in calls(ctx.calls)
    assert output() =~ "installed dev.lagrange.seat.prune"
  end

  @tag scenario: "testing/FR-1342/S2"
  test "a second install from a linked worktree changes nothing", ctx do
    repo = repo!(ctx.dir, "repo")
    lane = Path.join(ctx.dir, "lane")
    GitFixture.git!(repo, ["worktree", "add", "-q", "-b", "lane", lane])
    Config.put_override(:root, repo)
    Install.run([])
    registry = File.read!(Seat.registry())
    plist = File.read!(Seat.plist_path())
    first = calls(ctx.calls)
    _ = output()

    Config.put_override(:root, lane)
    Install.run([])

    assert File.read!(Seat.registry()) == registry
    assert File.read!(Seat.plist_path()) == plist
    assert calls(ctx.calls) -- first == [["print", "gui/501/dev.lagrange.seat.prune"]]
    assert output() =~ "already installed"
  end

  @tag scenario: "testing/FR-1342/S1"
  test "--no-load writes the plist and does not call launchctl", ctx do
    Config.put_override(:root, repo!(ctx.dir, "repo"))
    Install.run(["--no-load"])
    assert File.exists?(Seat.plist_path())
    assert calls(ctx.calls) == []
  end

  defp lane!(repo, lanes, name) do
    path = Path.join(lanes, name)
    GitFixture.git!(repo, ["worktree", "add", "-q", "-b", name, path])
    GitFixture.put!(path, "#{name}.txt", name)
    GitFixture.commit!(path, name)
    path
  end

  defp land!(repo, name) do
    GitFixture.git!(repo, [
      "-c",
      "user.name=t",
      "-c",
      "user.email=t@t",
      "merge",
      "-q",
      "--no-ff",
      "-m",
      "land",
      name
    ])
  end

  @tag scenario: "testing/FR-1342/S3"
  test "the daily run prunes each registered repository and keeps what is not finished", ctx do
    repos = for n <- ["one", "two"], do: repo!(ctx.dir, n)

    shapes =
      for repo <- repos do
        lanes = repo <> "-lanes"
        clean = lane!(repo, lanes, "clean")
        unclean = lane!(repo, lanes, "unclean")
        unmerged = lane!(repo, lanes, "unmerged")
        land!(repo, "clean")
        land!(repo, "unclean")
        GitFixture.put!(unclean, "dirt.txt", "d")
        {clean, unclean, unmerged}
      end

    gone = Path.join(ctx.dir, "gone")
    File.mkdir_p!(Path.dirname(Seat.registry()))
    File.write!(Seat.registry(), Enum.join(repos ++ [gone], "\n") <> "\n")

    runner = fn path ->
      {:ok, lines} = Agent.start_link(fn -> [] end)
      Prune.run(path, report: fn line -> Agent.update(lines, &[line | &1]) end)
      {lines |> Agent.get(& &1) |> Enum.reverse() |> Enum.join("\n"), 0}
    end

    Config.put_override(:seat, Keyword.put(ctx.seat, :runner, runner))

    assert SeatPrune.run([]) == :ok

    for {clean, unclean, unmerged} <- shapes do
      refute File.exists?(clean)
      assert File.exists?(unclean)
      assert File.exists?(unmerged)
    end

    assert output() =~ "skip #{gone}: not a repository"
  end

  @tag scenario: "testing/FR-1342/S4"
  test "a seat that is not macOS gets no plist", ctx do
    repo = repo!(ctx.dir, "repo")
    Config.put_override(:root, repo)
    Config.put_override(:seat, Keyword.put(ctx.seat, :os, :other))

    Install.run([])

    assert File.read!(Seat.registry()) == repo <> "\n"
    refute File.exists?(Seat.plist_path())
    assert output() =~ "lane.new"
    assert calls(ctx.calls) == []
  end
end
