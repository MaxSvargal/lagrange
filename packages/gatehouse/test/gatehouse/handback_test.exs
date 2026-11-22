defmodule Gatehouse.HandbackTest do
  @moduledoc """
  `mix gatehouse.handback` with a loop host (`testing/FR-1210`,
  `testing/FR-1211`): with `handback: [host:]` in `.gatehouse.exs` the
  workstation runs only the fast checks, which take no heavy-run slot, and
  the heavy tiers run on the host through `lagrange-prepush`; with no host
  it runs the whole prepush gate locally as before. The local command and
  every host command run through seams, so no ssh and no gate run here.
  """
  use ExUnit.Case, async: true

  # protects: testing/FR-1210, testing/FR-1211, coding-loop/FR-389

  alias Gatehouse.{Gates, Handback, Verdicts}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @host "dev@host"
  @path "/srv/prepush"

  setup %{tmp_dir: dir} do
    main = Path.join(dir, "main")
    File.mkdir_p!(Path.join(main, "lib"))
    File.write!(Path.join(main, ".gitignore"), "_build/\ndeps\n")
    File.write!(Path.join(main, "lib/a.ex"), "defmodule A, do: nil\n")
    git!(main, ["init", "-q", "-b", "main"])
    git!(main, ["config", "user.name", "t"])
    git!(main, ["config", "user.email", "t@t"])
    record!(main, "base")

    lane = Path.join(dir, "lane")
    git!(main, ["worktree", "add", "-q", "-b", "lane", lane])
    File.write!(Path.join(lane, "lib/b.ex"), "defmodule B, do: nil\n")
    record!(lane, "lane work")

    {:ok, main: main, lane: lane}
  end

  defp configure!(lane) do
    File.write!(
      Path.join(lane, ".gatehouse.exs"),
      inspect(handback: [host: @host, path: @path, remote: "server"])
    )

    record!(lane, "name the loop host")
    git!(lane, ["rev-parse", "HEAD"])
  end

  defp record!(dir, message) do
    git!(dir, ["add", "-A"])
    git!(dir, ["commit", "-qm", message])
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end

  # A local run that passes, reporting each argv it was given.
  defp local(test) do
    fn argv, _dir, _env ->
      send(test, {:local, argv})
      {"", 0}
    end
  end

  # A host whose mirror holds `head`, whose prepush exits `wait_status` and
  # whose ledger records the pass of `head` on its tree.
  defp host(test, lane, head, wait_status \\ 0) do
    tree = git!(lane, ["rev-parse", head <> "^{tree}"])

    fn command, args ->
      send(test, {:host, command, args})

      case {command, List.last(args)} do
        {"git", _} ->
          {"#{head}\trefs/heads/lane\n", 0}

        {"ssh", "lagrange-prepush --wait " <> _} ->
          {"prepush #{String.slice(head, 0, 8)} done\n", wait_status}

        {"ssh", "lagrange-prepush " <> _} ->
          {"unit lagrange-prepush-x\n", 0}

        {"ssh", "cat -- " <> _} ->
          {"prepush\t#{head}\t#{tree}\n", 0}
      end
    end
  end

  # The records patch a host derive phase writes for `head`: a rehearsal
  # record added, as `git diff --binary`, and the tree it proved; the lane
  # is put back at `head`.
  defp derived(lane) do
    File.mkdir_p!(Path.join(lane, "openspec/changes/c"))
    File.write!(Path.join(lane, "openspec/changes/c/rehearsal.txt"), "tree: proved\n")
    git!(lane, ["add", "-A"])
    patch = git!(lane, ["diff", "--cached", "--binary"]) <> "\n"
    tree = git!(lane, ["write-tree"])
    git!(lane, ["reset", "-q", "--hard"])
    {patch, tree}
  end

  # A host whose prepush of `head` passed on the derived `tree`, naming its
  # log; `records` is what the records patch beside it holds, "" for none.
  defp derived_host(test, head, tree, records) do
    log = "/logs/prepush-#{String.slice(head, 0, 8)}.log"
    patch = "/logs/prepush-#{String.slice(head, 0, 8)}.records.patch"

    fn command, args ->
      send(test, {:host, command, args})

      case {command, List.last(args)} do
        {"git", _} ->
          {"#{head}\trefs/heads/lane\n", 0}

        {"ssh", "lagrange-prepush --wait " <> short} ->
          {"prepush #{short} passed; log #{log}\n", 0}

        {"ssh", "lagrange-prepush " <> _} ->
          {"unit lagrange-prepush-x\n", 0}

        {"ssh", "if test -e " <> rest} ->
          assert String.starts_with?(rest, patch <> ";")
          {records, 0}

        {"ssh", "cat -- " <> _} ->
          {"prepush\t#{head}\t#{tree}\n", 0}
      end
    end
  end

  defp refused(test) do
    fn command, args ->
      send(test, {:host, command, args})
      {"ssh: connect to host host port 22: Connection refused\n", 255}
    end
  end

  defp infos do
    receive do
      {:mix_shell, :info, [line]} -> [line | infos()]
    after
      0 -> []
    end
  end

  @tag scenario: "testing/FR-1210/S1"
  test "testing/FR-1210/S1 with a loop host the workstation runs only the fast checks", ctx do
    configure!(ctx.lane)

    Handback.run(ctx.lane, cmd: local(self()), host_cmd: refused(self()))

    assert_received {:local, argv}
    # `Gatehouse.Gates.main/3` takes the heavy-run slot for `prepush` alone,
    # and only the prepush gate holds the canary.
    assert argv == ["mix", "gatehouse.run", "precommit", "--all", "--json"]
    refute Enum.any?(argv, &(&1 =~ ~r/prepush|canary/))
    refute_received {:local, _}

    assert Enum.any?(infos(), &(&1 =~ "heavy tiers left to #{@host}: test.affected"))
  end

  @tag scenario: "gates/FR-068/S1"
  test "gates/FR-068/S1 a loop host named by seat comes from the seats file", ctx do
    seats = Path.join(ctx.tmp_dir, "seats.exs")
    File.write!(seats, inspect([{"main", [loop: [host: @host]]}]))

    Gatehouse.Config.put_scoped(:env, %{
      "GATEHOUSE_LOCAL_ONLY" => nil,
      "GATEHOUSE_HEAVY_SEATS" => nil
    })

    Gatehouse.Config.put_scoped(:host_seats_file, seats)

    File.write!(
      Path.join(ctx.lane, ".gatehouse.exs"),
      inspect(handback: [seat: "loop", path: @path, remote: "server"])
    )

    record!(ctx.lane, "name the loop seat")

    Handback.run(ctx.lane, cmd: local(self()), host_cmd: refused(self()))

    assert_received {:local, ["mix", "gatehouse.run", "precommit", "--all", "--json"]}
    assert Enum.any?(infos(), &(&1 =~ "heavy tiers left to #{@host}: test.affected"))
  end

  @tag scenario: "testing/FR-1210/S2"
  test "testing/FR-1210/S2 with no loop host the whole prepush gate runs locally", ctx do
    assert {:ok, verdict} =
             Handback.run(ctx.lane, cmd: local(self()), host_cmd: refused(self()))

    assert_received {:local, ["mix", "gatehouse.run", "prepush", "--json"]}
    refute_received {:host, _, _}
    assert verdict["status"] == "ok"
    assert Enum.any?(infos(), &(&1 =~ "no loop host in .gatehouse.exs"))
  end

  test "the hand-back's gate runs with GATEHOUSE_HANDBACK=1, so time_budget may refuse", ctx do
    test = self()

    cmd = fn _argv, _dir, env ->
      send(test, {:env, env})
      {"", 0}
    end

    assert {:ok, _verdict} = Handback.run(ctx.lane, cmd: cmd, host_cmd: refused(self()))
    assert_received {:env, env}
    assert {"GATEHOUSE_HANDBACK", "1"} in env
  end

  @tag scenario: "testing/FR-1211/S1"
  test "testing/FR-1211/S1 a local pass and the host's imported pass record ok", ctx do
    head = configure!(ctx.lane)

    assert {:ok, verdict} =
             Handback.run(ctx.lane, cmd: local(self()), host_cmd: host(self(), ctx.lane, head))

    assert_received {:host, "ssh", [_, _, @host, "lagrange-prepush lane " <> ^head]}
    assert_received {:host, "ssh", [_, _, @host, "lagrange-prepush --wait " <> short]}
    assert String.starts_with?(head, short)
    assert Verdicts.fetch(ctx.lane, verdict["tree"], "handback")["status"] == "ok"
    assert verdict["commit"] == head
    assert Gates.passed?("prepush", head, ctx.lane)
  end

  @tag scenario: "testing/FR-1211/S2"
  test "testing/FR-1211/S2 an unreachable host leaves pending-heavy and names the commands",
       ctx do
    head = configure!(ctx.lane)

    assert {:error, message} =
             Handback.run(ctx.lane, cmd: local(self()), host_cmd: refused(self()))

    assert message =~ "pending-heavy"
    assert message =~ "lagrange-prepush lane #{head}"
    assert message =~ "lagrange-prepush --wait #{String.slice(head, 0, 8)}"
    assert message =~ "mix gatehouse.passed.import prepush #{head} --from #{@host}:#{@path}"

    assert [%{"status" => "pending-heavy", "commit" => ^head}] = Verdicts.all(ctx.lane)
    refute Gates.passed?("prepush", head, ctx.lane)
  end

  test "a host pass with a records patch lands on the lane as one records commit", ctx do
    head = configure!(ctx.lane)
    {patch, proved} = derived(ctx.lane)
    host = derived_host(self(), head, proved, patch)

    assert {:ok, _verdict} = Handback.run(ctx.lane, cmd: local(self()), host_cmd: host)

    new = git!(ctx.lane, ["rev-parse", "HEAD"])
    assert git!(ctx.lane, ["rev-parse", "HEAD^"]) == head
    assert git!(ctx.lane, ["rev-parse", "HEAD^{tree}"]) == proved

    assert git!(ctx.lane, ["log", "-1", "--format=%(trailers:key=Records-For,valueonly)"]) ==
             head

    assert git!(ctx.lane, ["diff", "--name-only", "HEAD^", "HEAD"]) ==
             "openspec/changes/c/rehearsal.txt"

    assert Gates.passed?("prepush", new, ctx.lane)
    refute Gates.passed?("prepush", head, ctx.lane)
    assert Enum.any?(infos(), &(&1 =~ "committed the records of #{head} as #{new}"))
  end

  test "a host pass with no records patch beside its log imports the pass of the head", ctx do
    head = configure!(ctx.lane)
    tree = git!(ctx.lane, ["rev-parse", head <> "^{tree}"])
    host = derived_host(self(), head, tree, "")

    assert {:ok, _verdict} = Handback.run(ctx.lane, cmd: local(self()), host_cmd: host)

    assert_received {:host, "ssh", [_, _, @host, "if test -e /logs/prepush-" <> _]}
    assert git!(ctx.lane, ["rev-parse", "HEAD"]) == head
    assert Gates.passed?("prepush", head, ctx.lane)
  end

  test "a red prepush on the host fails the hand-back and imports nothing", ctx do
    head = configure!(ctx.lane)

    assert {:error, message} =
             Handback.run(ctx.lane, cmd: local(self()), host_cmd: host(self(), ctx.lane, head, 1))

    assert message =~ "hand-back failed"

    assert [%{"status" => "failed", "failed" => [%{"step" => "host prepush"}]}] =
             Verdicts.all(ctx.lane)

    refute_received {:host, "ssh", [_, _, @host, "cat -- " <> _]}
  end

  test "a mirror without the lane's head names the push and starts nothing", ctx do
    head = configure!(ctx.lane)

    stale = fn
      "git", _args -> {"0000000000000000000000000000000000000000\trefs/heads/lane\n", 0}
      command, args -> flunk("ran #{command} #{inspect(args)}")
    end

    assert {:error, message} = Handback.run(ctx.lane, cmd: local(self()), host_cmd: stale)
    assert message =~ "pending-heavy"
    assert message =~ "git push server lane"
    assert message =~ "lagrange-prepush lane #{head}"
  end

  test "a failing fast check fails the hand-back before the host runs", ctx do
    configure!(ctx.lane)
    red = fn _argv, _dir, _env -> {"compile failed: lib/b.ex:1: undefined\n", 1} end

    assert {:error, message} = Handback.run(ctx.lane, cmd: red, host_cmd: refused(self()))
    assert message =~ "hand-back failed"
    refute_received {:host, _, _}
    assert [%{"status" => "failed"}] = Verdicts.all(ctx.lane)
  end
end
