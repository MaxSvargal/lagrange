# protects: the seat registers each repository once, installs one idempotent daily LaunchAgent on macOS and none elsewhere, and the daily run prunes each registered repository without removing an unclean or unmerged worktree (testing/FR-1342)
defmodule Mix.Tasks.GatehouseSeatInstallTest do
  use ExUnit.Case, async: true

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
    Config.put_scoped(:seat, seat)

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
    Config.put_scoped(:root, repo)

    Install.run([])

    assert File.read!(Seat.Prune.registry()) == repo <> "\n"
    plist = File.read!(Seat.Prune.plist_path())
    assert plist =~ "<string>dev.lagrange.seat.prune</string>"
    assert plist =~ "<string>gatehouse.seat.prune</string>"
    assert plist =~ "<string>/opt/mix</string>"
    assert plist =~ "<key>Hour</key><integer>4</integer>"
    assert plist =~ Path.join(ctx.home, "Library/Logs/lagrange/seat-prune.log")
    assert plist =~ "<key>WorkingDirectory</key><string>#{repo}</string>"
    assert ["print", "bootstrap"] == calls(ctx.calls) |> Enum.map(&hd/1)
    assert ["bootstrap", "gui/501", Seat.Prune.plist_path()] in calls(ctx.calls)
    assert output() =~ "installed dev.lagrange.seat.prune"
  end

  @tag scenario: "testing/FR-1342/S2"
  test "a second install from a linked worktree changes nothing", ctx do
    repo = repo!(ctx.dir, "repo")
    lane = Path.join(ctx.dir, "lane")
    GitFixture.git!(repo, ["worktree", "add", "-q", "-b", "lane", lane])
    Config.put_scoped(:root, repo)
    Install.run([])
    registry = File.read!(Seat.Prune.registry())
    plist = File.read!(Seat.Prune.plist_path())
    first = calls(ctx.calls)
    _ = output()

    Config.put_scoped(:root, lane)
    Install.run([])

    assert File.read!(Seat.Prune.registry()) == registry
    assert File.read!(Seat.Prune.plist_path()) == plist
    assert calls(ctx.calls) -- first == [["print", "gui/501/dev.lagrange.seat.prune"]]
    assert output() =~ "already installed"
  end

  @tag scenario: "testing/FR-1342/S1"
  test "--no-load writes the plist and does not call launchctl", ctx do
    Config.put_scoped(:root, repo!(ctx.dir, "repo"))
    Install.run(["--no-load"])
    assert File.exists?(Seat.Prune.plist_path())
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
    File.mkdir_p!(Path.dirname(Seat.Prune.registry()))
    File.write!(Seat.Prune.registry(), Enum.join(repos ++ [gone], "\n") <> "\n")

    runner = fn path, _env ->
      {:ok, lines} = Agent.start_link(fn -> [] end)
      Prune.run(path, report: fn line -> Agent.update(lines, &[line | &1]) end)
      {lines |> Agent.get(& &1) |> Enum.reverse() |> Enum.join("\n"), 0}
    end

    Config.put_scoped(:seat, Keyword.put(ctx.seat, :runner, runner))

    assert SeatPrune.run([]) == :ok

    for {clean, unclean, unmerged} <- shapes do
      refute File.exists?(clean)
      assert File.exists?(unclean)
      assert File.exists?(unmerged)
    end

    assert output() =~ "skip #{gone}: not a repository"
  end

  @tag scenario: "testing/FR-12283/S7"
  test "the repositories share the budget and each still to run gets its part", ctx do
    repos =
      for n <- ["one", "two"] do
        repo = repo!(ctx.dir, n)
        lane!(repo, repo <> "-lanes", "clean")
        repo
      end

    File.mkdir_p!(Path.dirname(Seat.Prune.registry()))
    File.write!(Seat.Prune.registry(), Enum.join(repos, "\n") <> "\n")
    Config.put_scoped(:env, %{"GATEHOUSE_PRUNE_BUDGET_SECONDS" => "1000"})
    test = self()

    runner = fn path, [{"GATEHOUSE_PRUNE_BUDGET_SECONDS", share}] ->
      send(test, {:share, path, String.to_integer(share)})
      {"", 0}
    end

    Config.put_scoped(:seat, Keyword.put(ctx.seat, :runner, runner))

    assert SeatPrune.run([]) == :ok

    assert_received {:share, _, first}
    assert_received {:share, _, second}
    assert first in 450..500
    assert second in 900..1000
  end

  @tag scenario: "testing/FR-12283/S8"
  test "the prune of a repository prints as it runs, with its budget", ctx do
    repo = repo!(ctx.dir, "one")
    lane!(repo, repo <> "-lanes", "clean")
    File.mkdir_p!(Path.dirname(Seat.Prune.registry()))
    File.write!(Seat.Prune.registry(), repo <> "\n")
    mix = Path.join(ctx.dir, "mix")

    File.write!(mix, "#!/bin/sh\necho \"$1 $GATEHOUSE_PRUNE_BUDGET_SECONDS\"\nexit 3\n")
    File.chmod!(mix, 0o755)
    Config.put_scoped(:env, %{"GATEHOUSE_PRUNE_BUDGET_SECONDS" => "77"})
    Config.put_scoped(:seat, Keyword.put(ctx.seat, :mix, mix))

    live = ExUnit.CaptureIO.capture_io(fn -> assert SeatPrune.run([]) == :ok end)

    assert live =~ ~r/gatehouse\.lanes\.prune 7[0-7]\n/
    assert output() =~ "#{repo}: exit 3"
  end

  @tag scenario: "testing/FR-1342/S4"
  test "a seat that is not macOS gets no plist", ctx do
    repo = repo!(ctx.dir, "repo")
    Config.put_scoped(:root, repo)
    Config.put_scoped(:seat, Keyword.put(ctx.seat, :os, :other))

    Install.run([])

    assert File.read!(Seat.Prune.registry()) == repo <> "\n"
    refute File.exists?(Seat.Prune.plist_path())
    assert output() =~ "lane.new"
    assert calls(ctx.calls) == []
  end
end
