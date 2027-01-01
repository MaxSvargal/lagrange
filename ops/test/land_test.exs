defmodule Ops.LandTest do
  @moduledoc """
  `coding-loop/FR-249`: one command merges branches onto `origin/main` in a
  prepared `land/` worktree, runs one `mix check` there and prints the
  atomic leased push to `main` and `green` without pushing; the first
  failing step stops it with its fix.

  `coding-loop/FR-256`: the ship queue lands each branch alone once it
  merges and compiles and queues the full check after.
  `coding-loop/FR-10242`: a branch that changes migrations lands only once
  their chain builds on a scratch database.
  """
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  # protects: coding-loop/FR-249
  # protects: coding-loop/FR-256
  # protects: coding-loop/FR-10242
  # protects: landing/FR-012
  # protects: landing/FR-017

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    stub = Path.join(dir, "bin/mix")
    File.mkdir_p!(Path.dirname(stub))

    File.write!(stub, """
    #!/usr/bin/env bash
    printf '%s %s %s\\n' "$(basename "$PWD")" "$GATEHOUSE_ACTOR" "$*" >> "#{dir}/mix.log"
    if [ "$1" = "${STUB_FAIL:-}" ]; then echo "$1 is red"; exit 1; fi
    if [ "$1" = "${STUB_LOST:-}" ]; then echo "$1 was ended for memory"; exit 75; fi
    if [ "$1" = compile ] && [ -f red.txt ]; then echo "compile is red"; exit 1; fi
    if [ "$1" = test ] && [ -f chain-red.txt ]; then
      echo "** (Postgrex.Error) ERROR 42703 (undefined_column) column \"tenant_id\" does not exist"
      echo "    priv/repo/migrations/20261217194840_add_budgets.exs:12: (migration)"
      exit 1
    fi
    if { [ "$1" = check ] || { [ "$1" = compile ] && [ "$(basename "$PWD")" = ship ]; }; } &&
      [ -n "${STUB_MOVE:-}" ]; then
      git --git-dir="#{dir}/origin.git" update-ref refs/heads/main "refs/heads/$STUB_MOVE"
    fi
    if [ "$1" = gatehouse.step ] && [ -f "#{dir}/real_guards" ]; then
      ERL_LIBS="#{Path.expand("../..", Application.app_dir(:gatehouse))}/lib" exec "#{System.find_executable("mix")}" "$@"
    fi
    [ "$1" = gatehouse.openspec.ash_sync ] && perl -pi -e 's/stale/current/' frozen/contract.md
    if [ "$1" = check ] && [ -n "${STUB_KEEP_MOVING:-}" ]; then
      g="git --git-dir=#{dir}/origin.git"
      new=$($g commit-tree -p refs/heads/main -m again 'refs/heads/main^{tree}')
      $g update-ref refs/heads/main "$new"
    fi
    if [ "$1" = deps.get ] && [ -n "${STUB_FAIL_DEPS:-}" ] && grep -q githooks "#{dir}/mix.log"; then
      echo "deps.get is red"; exit 1
    fi
    if [ "$1" = lagrange.loop ] && [ "$2" = rehearse ]; then
      for name in "${@:3}"; do
        mkdir -p "openspec/changes/$name" && echo "tree: fresh" > "openspec/changes/$name/rehearsal.txt"
      done
    fi
    exit 0
    """)

    File.chmod!(stub, 0o755)

    origin = Path.join(dir, "origin.git")
    main = Path.join(dir, "repo")
    git(dir, ["init", "-q", "--bare", "-b", "main", origin])
    git(dir, ["clone", "-q", origin, main])
    git(main, ["config", "core.hooksPath", dir])
    put(main, ".gatehouse.exs", "[]\n")
    put(main, "mix.exs", "")
    put(main, "mix.lock", "%{}\n")
    put(main, ".gitignore", "deps/\n_build/\n")
    commit(main, "init")
    git(main, ["push", "-q", "origin", "main", "main:green"])

    for name <- ["one", "two"] do
      git(main, ["switch", "-q", "-c", "lane/" <> name, "main"])
      put(main, name <> ".txt", name)
      commit(main, name)
    end

    git(main, ["switch", "-q", "-c", "side", "main"])
    put(main, "side.txt", "side")
    commit(main, "side")
    git(main, ["push", "-q", "origin", "side"])
    git(main, ["switch", "-q", "-c", "locked", "main"])
    put(main, "mix.lock", "%{locked: 1}\n")
    commit(main, "locked")
    git(main, ["push", "-q", "origin", "locked"])

    git(main, ["switch", "-q", "-c", "lane/lock", "main"])
    put(main, "mix.lock", "%{lane: 1}\n")
    commit(main, "lane lock")

    git(main, ["switch", "-q", "main"])

    env = [{"PATH", Path.dirname(stub) <> ":" <> System.get_env("PATH")} | identity()]

    {:ok,
     main: main,
     origin: origin,
     log: Path.join(dir, "mix.log"),
     wt: Path.join(dir, "repo-wt/land-one"),
     opts: [mix: stub, env: env]}
  end

  @tag scenario: "coding-loop/FR-249/S1"
  test "branches merge in a land tree, the gates pass and nothing is pushed", ctx do
    before = String.trim(rev(ctx.origin, "main"))

    assert {{:ok, push}, _} = land(ctx, ["lane/one", "lane/two"])

    assert push =~
             "git -C #{ctx.wt} push --atomic --force-with-lease=refs/heads/main:#{before} " <>
               "--force-with-lease=refs/heads/green:#{before} origin HEAD:main HEAD:green"

    assert String.trim(git(ctx.wt, ["branch", "--show-current"])) == "land/one"
    assert File.read!(Path.join(ctx.wt, "one.txt")) == "one"
    assert File.read!(Path.join(ctx.wt, "two.txt")) == "two"

    assert File.read!(ctx.log) =~ "land-one orchestrator check\n"
    assert gates(ctx) == ["check"]
    assert String.trim(rev(ctx.origin, "main")) == before
    assert String.trim(rev(ctx.origin, "green")) == before
  end

  @tag subject: "Ops.Land.run/3"
  test "a gate that ended with no verdict asks for the same command, not for a fix", ctx do
    lost = Keyword.update!(ctx.opts, :env, &[{"STUB_LOST", "check"} | &1])

    assert {{:error, message}, _} = land(%{ctx | opts: lost}, ["lane/one"])
    assert message =~ "`mix check` exited 75"
    assert message =~ "with no verdict; run this command again"
    refute message =~ "fix:"
  end

  @tag scenario: "coding-loop/FR-249/S2"
  test "a red gate stops the landing with its fix and a second run continues", ctx do
    red = Keyword.update!(ctx.opts, :env, &[{"STUB_FAIL", "check"} | &1])

    assert {{:error, message}, _} = land(%{ctx | opts: red}, ["lane/one", "lane/two"])
    assert message =~ "`mix check` failed in #{ctx.wt}"
    assert message =~ "fix:"
    refute message =~ "push --atomic"

    assert {{:ok, _push}, _} = land(ctx, ["lane/one", "lane/two"])
    assert gates(ctx) == ["check", "check"]
  end

  @tag scenario: "coding-loop/FR-249/S3"
  test "origin/main moving in every round stops the landing before a push", ctx do
    moved = Keyword.update!(ctx.opts, :env, &[{"STUB_KEEP_MOVING", "1"} | &1])

    assert {{:error, message}, _} = land(%{ctx | opts: moved}, ["lane/one", "lane/two"])
    assert message =~ "origin/main moved"
    assert message =~ "git -C #{ctx.wt} merge --no-edit origin/main"
  end

  @tag scenario: "coding-loop/FR-251/S3"
  test "main moving during both gate rounds fails with the merge fix", ctx do
    moved = Keyword.update!(ctx.opts, :env, &[{"STUB_KEEP_MOVING", "1"} | &1])

    assert {{:error, message}, _} = land(%{ctx | opts: moved}, ["lane/one"])
    assert message =~ "origin/main moved"
    refute message =~ "push --atomic"
  end

  @tag scenario: "coding-loop/FR-249/S4"
  test "an unknown branch creates nothing; a conflict names the fix", ctx do
    assert {{:error, message}, _} = land(ctx, ["lane/one", "lane/none"])
    assert message =~ "no such branch: lane/none"
    refute File.exists?(Path.join(Path.dirname(ctx.wt), "land-one"))

    git(ctx.main, ["switch", "-q", "-c", "lane/clash", "main"])
    put(ctx.main, "one.txt", "clash")
    commit(ctx.main, "clash")
    git(ctx.main, ["switch", "-q", "main"])

    assert {{:error, message}, _} = land(ctx, ["lane/one", "lane/clash"], name: "clash")
    assert message =~ "merging lane/clash failed"
    assert message =~ "commit --no-edit"
    refute File.exists?(ctx.log) and File.read!(ctx.log) =~ "land-clash orchestrator check"
  end

  @tag scenario: "coding-loop/FR-249/S5"
  test "a main ahead of green is proved whole", ctx do
    green = String.trim(rev(ctx.origin, "green"))
    git(ctx.origin, ["update-ref", "refs/heads/main", "refs/heads/side"])
    main = String.trim(rev(ctx.origin, "main"))

    assert {{:ok, push}, _} = land(ctx, ["lane/one"])

    assert File.read!(ctx.log) =~ "land-one orchestrator check\n"
    refute File.read!(ctx.log) =~ "--since"

    assert push =~
             "--force-with-lease=refs/heads/main:#{main} " <>
               "--force-with-lease=refs/heads/green:#{green} origin HEAD:main HEAD:green"
  end

  test "an origin without green leases main alone", ctx do
    git(ctx.origin, ["update-ref", "-d", "refs/heads/green"])
    main = String.trim(rev(ctx.origin, "main"))

    assert {{:ok, push}, _} = land(ctx, ["lane/one"])

    refute File.read!(ctx.log) =~ "--since"

    assert push =~
             "push --atomic --force-with-lease=refs/heads/main:#{main} origin HEAD:main HEAD:green"
  end

  @tag scenario: "coding-loop/FR-251/S1"
  test "a main that moved before the run is in the tree before the gates", ctx do
    red = Keyword.update!(ctx.opts, :env, &[{"STUB_FAIL", "check"} | &1])
    assert {{:error, _}, _} = land(%{ctx | opts: red}, ["lane/one", "lane/two"])
    git(ctx.origin, ["update-ref", "refs/heads/main", "refs/heads/side"])

    assert {{:ok, push}, _} = land(ctx, ["lane/one", "lane/two"])

    assert push =~ "push --atomic"
    assert File.read!(Path.join(ctx.wt, "side.txt")) == "side"

    assert gates(ctx) == ["check", "check"]
  end

  @tag scenario: "coding-loop/FR-251/S2"
  test "a main that moved during the gates is merged and the gates rerun", ctx do
    moved = Keyword.update!(ctx.opts, :env, &[{"STUB_MOVE", "side"} | &1])

    assert {{:ok, push}, _} = land(%{ctx | opts: moved}, ["lane/one", "lane/two"])

    assert push =~ "push --atomic"
    assert File.read!(Path.join(ctx.wt, "side.txt")) == "side"

    assert gates(ctx) == ["check", "check"]
  end

  @tag scenario: "coding-loop/FR-251/S4"
  test "a conflicting main is aborted with its paths before any gate", ctx do
    red = Keyword.update!(ctx.opts, :env, &[{"STUB_FAIL", "check"} | &1])
    assert {{:error, _}, _} = land(%{ctx | opts: red}, ["lane/one"])

    put(ctx.main, "one.txt", "other")
    commit(ctx.main, "other")
    git(ctx.main, ["push", "-q", "origin", "main"])
    before = gates(ctx)

    assert {{:error, message}, _} = land(ctx, ["lane/one"])
    assert message =~ "origin/main"
    assert message =~ "one.txt"
    assert message =~ "merge --no-edit origin/main"

    refute File.exists?(
             Path.join(git(ctx.wt, ["rev-parse", "--git-dir"]) |> String.trim(), "MERGE_HEAD")
           )

    assert gates(ctx) == before
  end

  @tag scenario: "coding-loop/FR-255/S1"
  test "a branch that moved mix.lock gets deps before the gates", ctx do
    assert {{:ok, _push}, _} = land(ctx, ["lane/lock"], name: "lock")

    assert steps(ctx) == ["deps.get", "check"]
  end

  @tag scenario: "coding-loop/FR-255/S2"
  test "a main that moved mix.lock before the run gets deps before the gates", ctx do
    red = Keyword.update!(ctx.opts, :env, &[{"STUB_FAIL", "check"} | &1])
    assert {{:error, _}, _} = land(%{ctx | opts: red}, ["lane/one"])
    git(ctx.origin, ["update-ref", "refs/heads/main", "refs/heads/locked"])

    assert {{:ok, _push}, _} = land(ctx, ["lane/one"])

    assert steps(ctx) == ["check", "deps.get", "check"]
  end

  @tag scenario: "coding-loop/FR-255/S3"
  test "a main that moved mix.lock during the gates gets deps before the rerun", ctx do
    moved = Keyword.update!(ctx.opts, :env, &[{"STUB_MOVE", "locked"} | &1])

    assert {{:ok, _push}, _} = land(%{ctx | opts: moved}, ["lane/one"])

    assert steps(ctx) == ["check", "deps.get", "check"]
  end

  @tag scenario: "coding-loop/FR-255/S4"
  test "a moved main that leaves mix.lock alone runs no deps", ctx do
    git(ctx.origin, ["update-ref", "refs/heads/main", "refs/heads/side"])

    assert {{:ok, _push}, _} = land(ctx, ["lane/one"])

    assert steps(ctx) == ["check"]
  end

  @tag scenario: "coding-loop/FR-255/S5"
  test "a failing deps.get stops the landing with its fix before any gate", ctx do
    red = Keyword.update!(ctx.opts, :env, &[{"STUB_FAIL_DEPS", "1"} | &1])

    assert {{:error, message}, _} = land(%{ctx | opts: red}, ["lane/lock"], name: "lock")
    assert message =~ "`mix deps.get` failed in #{Path.join(Path.dirname(ctx.wt), "land-lock")}"
    assert message =~ "fix:"
    assert steps(ctx) == ["deps.get"]
  end

  # protects: coding-loop/FR-1972 a land starts no real agent turn
  @tag scenario: "coding-loop/FR-1972/S2"
  test "stale and missing rehearsal records start no turn and land as they are", ctx do
    git(ctx.main, ["switch", "-q", "-c", "lane/loop", "main"])
    put(ctx.main, "packages/lagrange_loop/lib/lagrange/loop/runner.ex", "a")
    put(ctx.main, "openspec/changes/old/rehearsal.txt", "tree: stale\n")
    put(ctx.main, "openspec/changes/fresh/tasks.md", "- [ ] 1.1 Do\n")
    commit(ctx.main, "loop\n\nChange: fresh")
    git(ctx.main, ["switch", "-q", "main"])

    assert {{:ok, _push}, _} = land(ctx, ["lane/loop"])

    wt = Path.join(Path.dirname(ctx.wt), "land-loop")
    refute File.read!(ctx.log) =~ "lagrange.loop rehearse"
    assert steps(ctx) == ["check"]
    refute git(wt, ["log", "--format=%s"]) =~ "Rehearse"
    assert File.read!(Path.join(wt, "openspec/changes/old/rehearsal.txt")) == "tree: stale\n"
    refute File.exists?(Path.join(wt, "openspec/changes/fresh/rehearsal.txt"))
  end

  defp steps(ctx) do
    ctx.log
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.map(&(&1 |> String.split(" ") |> Enum.at(2)))
    |> Enum.drop_while(&(&1 != "gatehouse.githooks"))
    |> Enum.drop(1)
  end

  defp gates(ctx) do
    ctx.log
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.map(&(&1 |> String.split(" ") |> Enum.at(2)))
    |> Enum.filter(&(&1 == "check"))
  end

  @tag scenario: "coding-loop/FR-256/S1"
  test "ship: a branch that does not compile stays, the next one lands", ctx do
    branch(ctx, "lane/red", %{"red.txt" => "red"})
    log = Path.join(ctx.tmp_dir, "decisions.tsv")

    assert {{:ok, report}, _} = ship(ctx, ["lane/red", "lane/one"], log: log)

    assert [{"lane/red", why}] = report.red
    assert why =~ "`mix compile`"
    assert [{"lane/one", sha}] = report.landed
    assert String.trim(rev(ctx.origin, "main")) == sha
    assert git(ctx.origin, ["ls-tree", "--name-only", "main"]) =~ "one.txt"
    refute git(ctx.origin, ["ls-tree", "--name-only", "main"]) =~ "red.txt"
    assert [row] = log |> File.read!() |> String.split("\n", trim: true)
    assert row =~ "land lane/one"
  end

  @tag scenario: "coding-loop/FR-256/S6"
  test "ship: a step that ended with no verdict is no red of the branch", ctx do
    for step <- ["compile", "gatehouse.static", "gatehouse.openspec.tree_check"] do
      lost = %{ctx | opts: Keyword.update!(ctx.opts, :env, &[{"STUB_LOST", step} | &1])}

      assert {{:ok, %{red: [], landed: [], lost: [{"lane/one", why}]} = report}, _} =
               ship(lost, ["lane/one"], [])

      assert why =~ "`mix #{step}"
      assert why =~ "exited 75"

      assert Ops.Ship.format(report) =~
               "no verdict: lane/one, run `mix lagrange.ship lane/one` again"
    end
  end

  @tag scenario: "gates/FR-1992/S3"
  test "ship: a branch that leaves a file that does not parse stays, the next one lands", ctx do
    branch(ctx, "lane/unparsed", %{"test/fixture.exs" => "f(for x <- [1], do: %{}, x)\n"})

    assert {{:ok, report}, _} = ship(ctx, ["lane/unparsed", "lane/one"], [])

    assert [{"lane/unparsed", why}] = report.red
    assert why =~ "test/fixture.exs: line 1"
    assert [{"lane/one", _sha}] = report.landed
    refute git(ctx.origin, ["ls-tree", "-r", "--name-only", "main"]) =~ "fixture.exs"
  end

  @tag scenario: "coding-loop/FR-256/S2"
  test "ship: each branch that compiles is pushed at once and logged", ctx do
    before = String.trim(rev(ctx.origin, "main"))
    log = Path.join(ctx.tmp_dir, "decisions.tsv")

    assert {{:ok, report}, _} = ship(ctx, ["lane/one", "lane/two"], log: log)

    assert [{"lane/one", one}, {"lane/two", two}] = report.landed
    assert String.trim(rev(ctx.origin, "main")) == two
    assert git(ctx.origin, ["rev-parse", two <> "^1"]) =~ one
    assert String.trim(rev(ctx.origin, "green")) == before
    assert gates(ctx) == []

    ran =
      ctx.log
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.map(&Enum.at(String.split(&1, " "), 2))

    assert Enum.count(ran, &(&1 == "compile")) == 2
    refute Enum.any?(ran, &(&1 in ["gatehouse.affected", "precommit", "check"]))

    assert [first, second] = log |> File.read!() |> String.split("\n", trim: true)
    assert Enum.at(String.split(first, "\t"), 3) == "push main " <> one
    assert Enum.at(String.split(second, "\t"), 4) == "land lane/two"
    assert List.last(String.split(first, "\t")) =~ "git diff --binary #{one} #{before}"
  end

  @tag scenario: "coding-loop/FR-256/S1"
  test "ship: branches named on origin land one after another, each archived there", ctx do
    for name <- ["lane/one", "lane/two"], do: git(ctx.main, ["push", "-q", "origin", name])
    git(ctx.main, ["fetch", "-q", "origin"])

    assert {{:ok, report}, _} = ship(ctx, ["origin/lane/one", "origin/lane/two"], [])

    assert Enum.map(report.landed, &elem(&1, 0)) == ["origin/lane/one", "origin/lane/two"]
    assert report.doubled == []
    assert git(ctx.origin, ["for-each-ref", "--format=%(refname)", "refs/heads/lane"]) == ""
    assert git(ctx.origin, ["for-each-ref", "--format=%(refname)", "refs/archive"]) =~ "lane/two"
  end

  @tag scenario: "coding-loop/FR-256/S3"
  test "ship: main moving under a branch builds it once more on the new main", ctx do
    moving = Keyword.update!(ctx.opts, :env, &[{"STUB_MOVE", "side"} | &1])

    assert {{:ok, %{landed: [{"lane/one", sha}], red: []}}, _} =
             ship(%{ctx | opts: moving}, ["lane/one"], [])

    assert String.trim(rev(ctx.origin, "main")) == sha
    side = String.trim(rev(ctx.origin, "side"))
    assert {_, 0} = System.cmd("git", ["-C", ctx.main, "merge-base", "--is-ancestor", side, sha])
  end

  @tag scenario: "coding-loop/FR-256/S4"
  test "ship: a branch conflicted after the drivers is left for one agent", ctx do
    branch(ctx, "lane/clash", %{"one.txt" => "clash"})

    assert {{:ok, report}, _} = ship(ctx, ["lane/one", "lane/clash", "lane/two"], [])

    assert Enum.map(report.landed, &elem(&1, 0)) == ["lane/one", "lane/two"]
    assert report.conflicted == [{"lane/clash", ["one.txt"]}]
    text = Ops.Ship.format(report)
    assert text =~ "conflicted, for one agent"
    assert text =~ "`mix lagrange.ship lane/clash`"
    assert text =~ "  lane/clash: one.txt"
    assert git(ctx.main, ["status", "--porcelain"]) == ""
  end

  @tag scenario: "landing/FR-005/S1"
  test "ship: two branches that append to one file both land, as the union", ctx do
    branch(ctx, "lane/a", %{".gitignore" => "deps/\n_build/\na/\n"})
    branch(ctx, "lane/b", %{".gitignore" => "deps/\n_build/\nb/\n"})

    assert {{:ok, %{landed: [{"lane/a", _}, {"lane/b", _}], conflicted: []}}, _} =
             ship(ctx, ["lane/a", "lane/b"], [])

    assert git(ctx.origin, ["show", "main:.gitignore"]) == "deps/\n_build/\na/\nb/\n"
  end

  @tag scenario: "coding-loop/FR-10242/S1"
  test "ship: a branch whose migrations do not build on a scratch database stays", ctx do
    migration = "priv/repo/migrations/20261217194840_add_budgets.exs"
    helper = %{"test/test_helper.exs" => "", migration => ""}
    branch(ctx, "lane/chain", Map.put(helper, "chain-red.txt", "red"))
    branch(ctx, "lane/table", Map.put(helper, migration, "table"))

    assert {{:ok, report}, _} = ship(ctx, ["lane/chain", "lane/one", "lane/table"], [])

    assert [{"lane/chain", why}] = report.red
    assert why =~ "the migration chain of . does not build on a scratch database at #{migration}"
    assert why =~ "42703"
    assert Enum.map(report.landed, &elem(&1, 0)) == ["lane/one", "lane/table"]
    ran = ctx.log |> File.read!() |> String.split("\n", trim: true)
    assert Enum.count(ran, &(&1 =~ " test --exclude test")) == 2
  end

  @tag scenario: "coding-loop/FR-256/S5"
  test "ship: the full check of the last head is queued, not waited on", ctx do
    assert {{:ok, report}, _} = ship(ctx, ["lane/one", "lane/two"], [])

    [_, {"lane/two", head}] = report.landed
    assert report.full == "run-7"
    root = ctx.main
    assert_received {:enqueued, ^root, ["mix", "check"], flags}
    assert flags == ["--branch", "main", "--sha", head, "--repo", root]
    assert Ops.Ship.format(report) =~ "full suite queued as heavy run run-7, not waited on"

    branch(ctx, "lane/red", %{"red.txt" => "red"})
    assert {{:ok, %{landed: [], full: nil}}, _} = ship(ctx, ["lane/red"], [])
    refute_received {:enqueued, _, _, _}
  end

  @tag scenario: "landing/FR-012/S1"
  test "ship: an agent's edit of a protected path stays out, the next branch lands", ctx do
    guarded(ctx)
    branch(ctx, "lane/frozen", %{"frozen/a" => "agent"})

    assert {{:ok, report}, _} = ship(ctx, ["lane/frozen", "lane/one"], [])

    assert [{"lane/frozen", why}] = report.red
    assert why =~ "readonly: frozen/a needs a commit of the person"
    assert [{"lane/one", _sha}] = report.landed
    refute git(ctx.origin, ["ls-tree", "-r", "--name-only", "main"]) =~ "frozen/a"
  end

  @tag scenario: "landing/FR-012/S2"
  test "ship: a person's edit of a protected path lands", ctx do
    guarded(ctx)
    branch(ctx, "lane/frozen", %{"frozen/a" => "person"})
    git(ctx.main, ["switch", "-q", "lane/frozen"])

    git(ctx.main, [
      "commit",
      "-q",
      "--amend",
      "--author=P <p@example.com>",
      "-m",
      "Freeze a\n\nApproved-By: person\nApproval-Rule: instruction\n" <>
        "Person: P <p@example.com>\nInstruction: ok\nCovers: frozen/**"
    ])

    git(ctx.main, ["switch", "-q", "main"])

    assert {{:ok, %{landed: [{"lane/frozen", _}], red: []}}, _} = ship(ctx, ["lane/frozen"], [])
    assert git(ctx.origin, ["show", "main:frozen/a"]) == "person"
  end

  @tag scenario: "landing/FR-017/S1"
  test "ship: a page the lane regenerated lands as its writer writes it", ctx do
    page = &"#{&2}\n<!-- ash-derived:start -->\n#{&1}\n<!-- ash-derived:end -->\n"
    put(ctx.main, ".gitattributes", "frozen/contract.md merge=regenerate\n")
    put(ctx.main, "frozen/contract.md", page.("stale", "# Page"))
    guarded(ctx)
    branch(ctx, "lane/region", %{"frozen/contract.md" => page.("by the lane", "# Page")})
    branch(ctx, "lane/beside", %{"frozen/contract.md" => page.("by the lane", "# Reworded")})

    {{:ok, report}, _} =
      Gatehouse.Config.with_scoped(:mix, ctx.opts[:mix], fn ->
        ship(ctx, ["lane/region", "lane/beside"], [])
      end)

    assert [{"lane/region", _sha}] = report.landed
    assert git(ctx.origin, ["show", "main:frozen/contract.md"]) == page.("current", "# Page")
    assert [{"lane/beside", why}] = report.red
    assert why =~ "readonly: frozen/contract.md needs a commit of the person"
  end

  @tag scenario: "coding-loop/FR-256/S2"
  test "ship: the push asks no recorded pass, the tree check runs before it", ctx do
    hook = Path.join(ctx.tmp_dir, "pre-push")
    File.write!(hook, "#!/bin/sh\necho precommit has no recorded pass; exit 1\n")
    File.chmod!(hook, 0o755)

    assert {{:ok, %{landed: [{"lane/one", _}]}}, _} = ship(ctx, ["lane/one"], [])

    red = Keyword.update!(ctx.opts, :env, &[{"STUB_FAIL", "gatehouse.openspec.tree_check"} | &1])
    assert {{:ok, report}, _} = ship(%{ctx | opts: red}, ["lane/two"], [])
    assert %{landed: [], red: [{"lane/two", why}]} = report
    assert why =~ "gatehouse.openspec.tree_check"
  end

  # guards: landing/FR-010
  test "ship: a fresh clone gets its hooks", ctx do
    git(ctx.main, ["config", "--unset", "core.hooksPath"])

    assert {{:ok, _report}, _} = ship(ctx, ["lane/one"], [])
    assert git(ctx.main, ["config", "core.hooksPath"]) =~ "gatehouse/priv/githooks"
  end

  @tag subject: "coding-loop/FR-241/a-task-landed-twice-is-reported"
  test "ship: a branch ticking a task main already landed lands and is reported", ctx do
    tasks = "openspec/changes/c/tasks.md"
    put(ctx.main, tasks, "- [ ] 1.1 First\n- [ ] 1.2 Second\n")
    commit(ctx.main, "tasks")
    git(ctx.main, ["push", "-q", "origin", "main"])
    branch(ctx, "lane/loop", %{tasks => "- [x] 1.1 First\n- [ ] 1.2 Second\n", "a.txt" => "a"})

    branch(ctx, "lane/dup", %{
      tasks => "- [x] 1.1 First\n- [ ] 1.2 Second\n",
      "b.txt" => "b"
    })

    assert {{:ok, report}, _} = ship(ctx, ["lane/loop", "lane/dup"], [])

    assert Enum.map(report.landed, &elem(&1, 0)) == ["lane/loop", "lane/dup"]
    assert report.doubled == [{"lane/dup", ["c 1.1"]}]

    assert Ops.Ship.format(report) =~
             "doubled: lane/dup also did c 1.1, which main landed first: keep main's, drop the branch's copy"
  end

  defp ship(ctx, branches, opts) do
    test = self()

    enqueue = fn dir, command, _env, flags ->
      send(test, {:enqueued, dir, command, flags})
      {:ok, "run-7"}
    end

    with_io(fn -> Ops.Ship.run(ctx.main, branches, opts ++ [enqueue: enqueue] ++ ctx.opts) end)
  end

  # A `readonly:` path and a person on `main`, judged by the real guards.
  defp guarded(ctx) do
    File.touch!(Path.join(ctx.tmp_dir, "real_guards"))
    put(ctx.main, ".gatehouse.exs", ~s([readonly: ["frozen/**"], persons: ["p@example.com"]]\n))

    put(ctx.main, "mix.exs", """
    defmodule ShipFixture.MixProject do
      use Mix.Project
      def project, do: [app: :ship_fixture, version: "0.1.0"]
    end
    """)

    commit(ctx.main, "guards")
    git(ctx.main, ["push", "-q", "origin", "main"])
  end

  defp branch(ctx, name, files) do
    git(ctx.main, ["switch", "-q", "-c", name, "main"])
    for {path, body} <- files, do: put(ctx.main, path, body)
    commit(ctx.main, name)
    git(ctx.main, ["switch", "-q", "main"])
  end

  defp land(ctx, branches, opts \\ []) do
    with_io(fn -> Ops.Land.run(ctx.main, branches, opts ++ ctx.opts) end)
  end

  defp identity do
    for {name, value} <- [
          {"GIT_AUTHOR_NAME", "t"},
          {"GIT_AUTHOR_EMAIL", "t@example.com"},
          {"GIT_COMMITTER_NAME", "t"},
          {"GIT_COMMITTER_EMAIL", "t@example.com"},
          {"GIT_CONFIG_GLOBAL", "/dev/null"}
        ],
        do: {name, value}
  end

  defp put(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp commit(root, message) do
    git(root, ["add", "-A"])
    git(root, ["commit", "-q", "-m", message])
  end

  defp rev(git_dir, ref), do: git(git_dir, ["rev-parse", ref])

  defp git(dir, args) do
    {out, 0} =
      System.cmd("git", ["-C", dir | explicit(dir) ++ args],
        env: identity(),
        stderr_to_stdout: true
      )

    out
  end

  defp explicit(dir) do
    if File.regular?(Path.join(dir, "HEAD")) and File.dir?(Path.join(dir, "objects")),
      do: ["--git-dir=."],
      else: []
  end
end
