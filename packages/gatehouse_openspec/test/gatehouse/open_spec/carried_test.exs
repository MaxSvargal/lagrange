defmodule Gatehouse.OpenSpec.CarriedTest do
  # protects: coding-loop/FR-10011 - work a branch already holds is not started again;
  # plain ExUnit because each case is a git history of a repository and its origin
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{Carried, LaneNew}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "mix"), "#!/usr/bin/env bash\nexit 0\n")
    File.chmod!(Path.join(bin, "mix"), 0o755)

    origin = Path.join(dir, "origin.git")
    git(dir, ~w(init -q --bare -b main #{origin}))

    main = Path.join(dir, "repo")
    put(main, "mix.exs", "")
    put(main, "mix.lock", "%{}\n")
    put(main, "openspec/changes/fix-it/tasks.md", "## 1. Fix\n\n- [ ] 1.1 Fix it\n")
    git_init(main)
    commit(main, "init")
    git(main, ["remote", "add", "origin", origin])
    git(main, ~w(push -q -u origin main))

    env = [{"PATH", bin <> ":" <> System.get_env("PATH")}]
    {:ok, main: main, env: env, wt: Path.join(dir, "wt/again")}
  end

  defp handback(main, branch, files, message, env \\ []) do
    git(main, ["checkout", "-q", "-b", branch])
    for {path, body} <- files, do: put(main, path, body)
    git(main, ~w(add -A))
    {_, 0} = System.cmd("git", ["commit", "-q", "--no-verify", "-m", message], cd: main, env: env)
    git(main, ["push", "-q", "origin", branch])
    git(main, ["checkout", "-q", "main"])
    git(main, ["branch", "-q", "-D", branch])
    rev(main, "origin/" <> branch)
  end

  defp rev(root, ref) do
    {out, 0} = System.cmd("git", ["-C", root, "rev-parse", ref])
    String.trim(out)
  end

  @tag scenario: "coding-loop/FR-10011/S1"
  test "an unlanded hand-back carrying the change refuses lane.new and the loop's run", ctx do
    head =
      handback(
        ctx.main,
        "lane/fix-1",
        %{"lib/a.ex" => "a"},
        "Fix it\n\nChange: fix-it\nTask: 1.1"
      )

    assert {:error, msg} =
             LaneNew.create(ctx.main, "again", change: "fix-it", dir: ctx.wt, env: ctx.env)

    assert msg =~ "lane/fix-1 at #{String.slice(head, 0, 12)}"
    assert msg =~ "mix lagrange.ship lane/fix-1"
    refute File.exists?(ctx.wt)
    assert {"", 0} = System.cmd("git", ["-C", ctx.main, "branch", "--list", "lane/again"])
    assert {"", 0} = System.cmd("git", ["-C", ctx.main, "ls-remote", "origin", "refs/claims/*"])

    assert [%{branch: "lane/fix-1", head: ^head}] = found = Carried.of(ctx.main, "fix-it")
    assert Carried.refusal("fix-it", found) =~ "mix lagrange.ship lane/fix-1"
    assert Carried.of(ctx.main, "fix-it", except: "lane/fix-1") == []
  end

  @tag scenario: "coding-loop/FR-10011/S1"
  test "a hand-back branch deleted on origin carries nothing, though its tracking ref stays",
       ctx do
    head =
      handback(
        ctx.main,
        "lane/fix-2",
        %{"lib/a.ex" => "a"},
        "Fix it\n\nChange: fix-it\nTask: 1.1"
      )

    git(ctx.main, ~w(push -q origin --delete lane/fix-2))
    git(ctx.main, ["update-ref", "refs/remotes/origin/lane/fix-2", head])

    assert Carried.of(ctx.main, "fix-it") == []
  end

  @tag scenario: "coding-loop/FR-10011/S2"
  test "a landed code commit naming an open task carries the change", ctx do
    put(ctx.main, "lib/a.ex", "a")
    commit(ctx.main, "Fix the thing\n\nChange: fix-it\nTask: 1.1")
    git(ctx.main, ~w(push -q origin main))
    sha = rev(ctx.main, "HEAD")

    assert [%{commit: ^sha, subject: "Fix the thing", tasks: ["1.1"]}] =
             found = Carried.of(ctx.main, "fix-it")

    text = Carried.refusal("fix-it", found)
    assert text =~ String.slice(sha, 0, 12)
    assert text =~ "Fix the thing"
    assert text =~ "task 1.1"
  end

  @tag scenario: "coding-loop/FR-10011/S4"
  test "a landed commit tasks.md names as progress of an open task carries nothing", ctx do
    put(ctx.main, "lib/a.ex", "a")
    commit(ctx.main, "Part of the thing\n\nChange: fix-it\nTask: 1.1")
    sha = rev(ctx.main, "HEAD")

    put(
      ctx.main,
      "openspec/changes/fix-it/tasks.md",
      "## 1. Fix\n\n- [ ] 1.1 Fix it\n  Progress: #{String.slice(sha, 0, 12)}\n"
    )

    commit(ctx.main, "Note the progress of 1.1")
    git(ctx.main, ~w(push -q origin main))

    assert Carried.of(ctx.main, "fix-it") == []
  end

  @tag scenario: "coding-loop/FR-10024/S1"
  test "a landed commit naming the change with no task carries nothing", ctx do
    put(ctx.main, "lib/a.ex", "a")
    commit(ctx.main, "Apply mix format to files that landed unformatted\n\nChange: fix-it")
    put(ctx.main, "docs/roadmap.md", "roadmap")
    commit(ctx.main, "Roadmap: goldens move from fix-it\n\nChange: fix-it\nApproved-By: person")
    git(ctx.main, ~w(push -q origin main))

    assert Carried.of(ctx.main, "fix-it") == []
  end

  defp git_calls(fun) do
    me = self()

    for module <- [System, Gatehouse.Child],
        do: :erlang.trace_pattern({module, :cmd, 3}, true, [:global])

    pid = spawn_link(fn -> receive do: (:go -> send(me, {:result, self(), fun.()})) end)
    :erlang.trace(pid, true, [:call, {:tracer, me}])
    send(pid, :go)
    result = receive do: ({:result, ^pid, result} -> result)
    ref = :erlang.trace_delivered(pid)
    receive do: ({:trace_delivered, ^pid, ^ref} -> :ok)
    {result, drain([])}
  end

  defp drain(acc) do
    receive do
      {:trace, _, :call, {_, :cmd, ["git", ["-C", _ | args], _]}} -> drain([args | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  @tag scenario: "coding-loop/FR-10011/S1"
  test "only the lane naming the change is tested against main, among thirty", ctx do
    for i <- 1..29 do
      git(ctx.main, ["checkout", "-q", "-b", "lane/other-#{i}", "main"])
      put(ctx.main, "lib/o#{i}.ex", "o")
      commit(ctx.main, "Other #{i}\n\nChange: other-#{i}")
    end

    git(ctx.main, ["checkout", "-q", "-b", "lane/fix-30", "main"])
    put(ctx.main, "lib/a.ex", "a")
    commit(ctx.main, "Fix it\n\nChange: fix-it\nTask: 1.1")
    put(ctx.main, "lib/b.ex", "b")
    commit(ctx.main, "More of it")
    git(ctx.main, ["checkout", "-q", "main"])
    git(ctx.main, ~w(push -q origin refs/heads/lane/*:refs/heads/lane/*))
    git(ctx.main, ~w(fetch -q origin))
    head = rev(ctx.main, "origin/lane/fix-30")

    {found, calls} = git_calls(fn -> Carried.of(ctx.main, "fix-it") end)

    assert [%{branch: "lane/fix-30", head: ^head, changes: ["fix-it"]}] = found
    assert found == for(h <- Carried.handbacks(ctx.main), "fix-it" in h.changes, do: h)

    assert [[_, _, _, _, ^head]] = for([_, "merge-tree" | _] = c <- calls, do: c)
    assert Enum.count(calls, &match?(["ls-remote" | _], &1)) == 1
    assert length(calls) < 15

    {[], calls} = git_calls(fn -> Carried.of(ctx.main, "nobody-names-it") end)
    refute Enum.any?(calls, &match?([verb | _] when verb in ~w(cherry ls-remote), &1))
    refute Enum.any?(calls, &match?([_, "merge-tree" | _], &1))
  end

  # guards: coding-loop/FR-10012 a watch tick that tests every unlanded lane
  # again although neither its tip nor main moved.
  test "a second listing asks git nothing about a branch whose tip and main did not move", ctx do
    for n <- 1..5,
        do: handback(ctx.main, "lane/o#{n}", %{"lib/o#{n}.ex" => "o"}, "O#{n}\n\nChange: fix-it")

    {found, first} = git_calls(fn -> Carried.handbacks(ctx.main) end)
    assert length(found) == 5
    assert length(first) > 5 * 4

    {^found, quiet} = git_calls(fn -> Carried.handbacks(ctx.main) end)
    assert Enum.map(quiet, &hd/1) -- ~w(symbolic-ref rev-parse for-each-ref log ls-remote) == []
    assert length(quiet) <= 6

    handback(ctx.main, "lane/o6", %{"lib/o6.ex" => "o"}, "O6\n\nChange: fix-it")
    {six, moved} = git_calls(fn -> Carried.handbacks(ctx.main) end)
    assert length(six) == 6
    assert length(for [_, "merge-tree" | _] = c <- moved, do: c) == 1
  end

  # guards: coding-loop/FR-10012 a watch tick that asks git about every
  # unlanded lane again after each commit on main.
  test "a move of main asks git again only about the branches it touches", ctx do
    for n <- 1..5,
        do: handback(ctx.main, "lane/o#{n}", %{"lib/o#{n}.ex" => "o"}, "O#{n}\n\nChange: fix-it")

    assert length(Carried.handbacks(ctx.main)) == 5

    main_moves(ctx.main, %{"lib/else.ex" => "e"})
    {found, calls} = git_calls(fn -> Carried.handbacks(ctx.main) end)
    assert length(found) == 5
    assert trials(calls) == 0

    main_moves(ctx.main, %{"lib/o3.ex" => "o"})
    {found, calls} = git_calls(fn -> Carried.handbacks(ctx.main) end)
    assert Enum.map(found, & &1.branch) |> Enum.sort() == ~w(lane/o1 lane/o2 lane/o4 lane/o5)
    assert trials(calls) == 1

    # A `Progress:` line in the change's tasks.md may cover any of its branches.
    sha = rev(ctx.main, "origin/lane/o1")
    tasks = "## 1. Fix\n\n- [ ] 1.1 Fix it\n  Progress: #{sha}\n"
    main_moves(ctx.main, %{"openspec/changes/fix-it/tasks.md" => tasks})

    assert Enum.map(Carried.handbacks(ctx.main), & &1.branch) |> Enum.sort() ==
             ~w(lane/o2 lane/o4 lane/o5)
  end

  # guards: coding-loop/FR-10012 a landing on a path every lane shares that asks
  # git again about work it cannot have landed.
  test "a landing on a shared path asks about no branch it cannot have landed", ctx do
    main_moves(ctx.main, %{"lib/shared.ex" => "top\n\n\n\nend\n"})

    for n <- 1..5 do
      files = %{"lib/o#{n}.ex" => "o", "lib/shared.ex" => "top\n\n\n\nend #{n}\n"}
      handback(ctx.main, "lane/o#{n}", files, "O#{n}\n\nChange: fix-it")
    end

    assert length(Carried.handbacks(ctx.main)) == 5

    main_moves(ctx.main, %{"lib/shared.ex" => "main\n\n\n\nend 2\n"})
    {found, calls} = git_calls(fn -> Carried.handbacks(ctx.main) end)
    assert length(found) == 5
    assert trials(calls) == 0

    main_moves(ctx.main, %{"lib/o2.ex" => "o"})
    {found, calls} = git_calls(fn -> Carried.handbacks(ctx.main) end)
    assert Enum.map(found, & &1.branch) |> Enum.sort() == ~w(lane/o1 lane/o3 lane/o4 lane/o5)
    assert trials(calls) == 1
  end

  # guards: coding-loop/FR-10012 a listing that lasts as long as there are lanes, or
  # that takes a branch git did not answer about for landed.
  test "a slow git ends a listing in its budget; later ones finish it, newest first", ctx do
    for n <- 1..12 do
      at = [{"GIT_COMMITTER_DATE", "@#{1_700_000_000 + n} +0000"}]
      handback(ctx.main, "lane/o#{n}", %{"lib/o#{n}.ex" => "o"}, "O#{n}\n\nChange: fix-it", at)
    end

    slow_git(ctx, "*merge-tree*) sleep 0.6 ;;")
    listing = fn -> Carried.handbacks(ctx.main, pass_ms: 4_000) end

    {us, found} = :timer.tc(listing)
    assert us < 9_000_000
    assert length(found) == 12
    known = for h <- found, h.known, do: h.branch
    assert known != [] and length(known) < 12
    assert known == Enum.take(for(n <- 1..12, do: "lane/o#{n}"), -length(known))

    refute Carried.known_landed?(ctx.main, rev(ctx.main, "origin/main"), hd(found).head, [
             "fix-it"
           ])

    assert Enum.any?(1..40, fn _ -> Enum.all?(listing.(), & &1.known) end)
  end

  # guards: coding-loop/FR-10012 one branch git never answers about that keeps
  # every listing from the others.
  test "a branch git hangs on is cut at its own bound and holds up no other", ctx do
    handback(ctx.main, "lane/o1", %{"lib/o1.ex" => "o"}, "O1\n\nChange: fix-it")
    at = [{"GIT_COMMITTER_DATE", "@4000000000 +0000"}]
    hung = handback(ctx.main, "lane/hung", %{"lib/h.ex" => "h"}, "H\n\nChange: fix-it", at)

    slow_git(ctx, "*merge-tree*#{hung}*) sleep 60 ;;")
    listing = fn -> Carried.handbacks(ctx.main, pass_ms: 20_000, branch_ms: 4_000) end
    states = fn found -> Map.new(found, &{&1.branch, &1.known}) end

    assert states.(listing.()) == %{"lane/o1" => true, "lane/hung" => false}
    {us, found} = :timer.tc(listing)
    assert states.(found) == %{"lane/o1" => true, "lane/hung" => false}
    assert us < 3_900_000
  end

  defp slow_git(ctx, clause) do
    path = Path.join(Path.dirname(ctx.main), "slow-git")
    File.write!(path, "#!/bin/sh\ncase \"$*\" in\n#{clause}\nesac\nexec git \"$@\"\n")
    File.chmod!(path, 0o755)
    Gatehouse.Config.put_scoped(:git, path)
  end

  defp trials(calls), do: length(for [_, "merge-tree" | _] <- calls, do: 1)

  defp main_moves(main, files) do
    for {path, body} <- files, do: put(main, path, body)
    git(main, ~w(add -A))
    git(main, ~w(commit -q --no-verify -m main-moves))
    git(main, ~w(push -q origin main))
  end

  @tag scenario: "coding-loop/FR-10011/S1"
  test "landed?/4 runs no merge driver of .gitattributes", ctx do
    marker = Path.join(Path.dirname(ctx.main), "driver-ran")
    put(ctx.main, ".gitattributes", "*.tsv merge=mark\n")
    put(ctx.main, "rows.tsv", "base\n")
    commit(ctx.main, "Rows")
    git(ctx.main, ["config", "merge.mark.driver", "touch #{marker}"])

    git(ctx.main, ~w(checkout -q -b lane/rows))
    put(ctx.main, "rows.tsv", "lane\n")
    commit(ctx.main, "Lane rows")
    git(ctx.main, ~w(checkout -q main))
    put(ctx.main, "rows.tsv", "main\n")
    commit(ctx.main, "Main rows")

    refute Carried.landed?(ctx.main, rev(ctx.main, "main"), rev(ctx.main, "lane/rows"), [])
    refute File.exists?(marker)
  end

  @tag scenario: "coding-loop/FR-10011/S3"
  test "another change's hand-back, a landed branch and a spec-only commit carry nothing", ctx do
    handback(ctx.main, "lane/other", %{"lib/o.ex" => "o"}, "Other\n\nChange: other\nTask: 1.1")

    landed =
      handback(
        ctx.main,
        "lane/landed",
        %{
          "lib/b.ex" => "b",
          "openspec/changes/fix-it/tasks.md" => "## 1. Fix\n\n- [x] 1.1 Fix it\n"
        },
        "Fix it\n\nChange: fix-it\nTask: 1.1"
      )

    git(ctx.main, ["merge", "-q", "--ff-only", landed])
    put(ctx.main, "openspec/changes/fix-it/notes.md", "notes")
    commit(ctx.main, "Note fix-it\n\nChange: fix-it")
    git(ctx.main, ~w(push -q origin main))

    assert Carried.of(ctx.main, "fix-it") == []
  end

  @tag scenario: "coding-loop/FR-10158/S1"
  test "a partial commit on main carrying an open task starts the run with a note", ctx do
    put(ctx.main, "lib/a.ex", "a")
    commit(ctx.main, "fix-it 1.1: settle the rows (partial)\n\nChange: fix-it\nTask: 1.1")
    git(ctx.main, ~w(push -q origin main))
    sha = rev(ctx.main, "HEAD")

    assert %{refusals: [], from: from, notes: [note]} = Carried.loop_start(ctx.main, ["fix-it"])
    assert from == %{}
    assert note =~ String.slice(sha, 0, 12)
    assert note =~ "(partial)"
    assert note =~ "task 1.1"
    assert note =~ "finish that task"
    assert note =~ "tick it with its records"
  end

  @tag scenario: "coding-loop/FR-10158/S2"
  test "two landed commits carrying an open gates task each get a note and refuse nothing",
       ctx do
    put(ctx.main, "lib/a.ex", "a")
    commit(ctx.main, "Fix the gate findings\n\nChange: fix-it\nTask: 1.1")
    first = rev(ctx.main, "HEAD")
    put(ctx.main, "lib/b.ex", "b")
    commit(ctx.main, "Fix the rest of the gate findings\n\nChange: fix-it\nTask: 1.1")
    second = rev(ctx.main, "HEAD")
    git(ctx.main, ~w(push -q origin main))

    assert %{refusals: [], notes: notes} = Carried.loop_start(ctx.main, ["fix-it"])
    text = Enum.join(notes, "\n")
    assert length(notes) == 2
    assert text =~ String.slice(first, 0, 12)
    assert text =~ String.slice(second, 0, 12)
  end

  @tag scenario: "coding-loop/FR-10159/S1"
  test "a hand-back that conflicts with main is continued, one that can land refuses", ctx do
    put(ctx.main, "lib/a.ex", "base\n")
    commit(ctx.main, "Base")
    git(ctx.main, ~w(push -q origin main))

    old = [{"GIT_COMMITTER_DATE", "@1700000000 +0000"}]
    handback(ctx.main, "lane/fix-old", %{"lib/a.ex" => "old\n"}, "Old\n\nChange: fix-it", old)
    newer = handback(ctx.main, "lane/fix-new", %{"lib/a.ex" => "new\n"}, "New\n\nChange: fix-it")
    put(ctx.main, "lib/a.ex", "main\n")
    commit(ctx.main, "Main moves on")
    git(ctx.main, ~w(push -q origin main))

    assert %{refusals: [], from: from, notes: [note]} = Carried.loop_start(ctx.main, ["fix-it"])
    assert from == %{"fix-it" => "origin/lane/fix-new"}
    assert note =~ "lane/fix-new at #{String.slice(newer, 0, 12)}"
    assert note =~ "conflicts with main"

    handback(ctx.main, "lane/fix-clean", %{"lib/c.ex" => "c"}, "Clean\n\nChange: fix-it")

    assert %{refusals: [refusal], from: from} = Carried.loop_start(ctx.main, ["fix-it"])
    assert from == %{}
    assert refusal =~ "mix lagrange.ship lane/fix-clean"
    refute refusal =~ "lane/fix-new"
  end
end
