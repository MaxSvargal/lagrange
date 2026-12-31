# protects: landing/FR-009 - a batch of lane branches reaches main through one command, and main is formatted and fresh after it.
# protects: landing/FR-010 - no landing pushes commits the commit hook's guards never judged.
# protects: landing/FR-012 - an agent's edit of a protected path stays out of a landing, whoever lands it.
# protects: landing/FR-011 - one dry run says what each branch would do, and a red branch does not hold the others back.
# protects: landing/FR-014 - a host without room never makes a branch red.
# protects: landing/FR-015 - a range without a held path lands before its slow checks, never before its tests.
# protects: landing/FR-016 - a test main already fails refuses no landing, a new red still does.
# protects: landing/FR-017 - what a lane wrote in a generated file neither refuses its landing nor reaches main.
# Plain ExUnit: each case lands real branches of a bare remote; `mix format` is the real one, the other steps' `mix` is a stub.
defmodule Gatehouse.HotfixLandBatchTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Config, GitFixture, HotfixLand}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    seed = Path.join(dir, "seed")
    File.mkdir_p!(seed)

    GitFixture.repo!(seed, %{
      "mix.exs" => """
      defmodule BatchFixture.MixProject do
        use Mix.Project
        def project, do: [app: :batch_fixture, version: "0.1.0"]
      end
      """,
      ".formatter.exs" => "[inputs: [\"lib/**/*.ex\"]]\n",
      ".gitattributes" => "gen.txt merge=regenerate\n",
      ".gatehouse.exs" =>
        ~s([merge_writers: [{"gen.txt", ["write_gen"]}], land: [prove: ["mix", "prepush"]], readonly: ["frozen/**"], persons: ["p@example.com"]]\n),
      "gen.txt" => "0\n",
      "lib/a.ex" => "defmodule A do\n  def n, do: 0\nend\n"
    })

    remote = Path.join(dir, "remote.git")
    GitFixture.git!(dir, ["clone", "-q", "--bare", seed, remote])

    # Every call is logged; `format` runs, `write_gen` writes what the merged tree holds.
    mix = Path.join(dir, "mix")

    File.write!(mix, """
    #!/bin/sh
    echo "$*" >> #{dir}/calls
    if [ "$(cat #{dir}/full 2>/dev/null)" = "$1" ]; then
      echo "lagrange-lane-gate: MemAvailable 900 MB, under the 6172 MB of demo; the host is busy"; exit 75
    fi
    case "$1" in
      format) exec #{System.find_executable("mix")} format ;;
      write_gen) ls lib > gen.txt; if grep -rq BROKEN lib; then echo writer: no lib/red.ex table; exit 1; fi ;;
      gatehouse.openspec.ash_sync) perl -pi -e s/stale/current/ contract.md ;;
      compile) [ -x #{dir}/on_compile ] && #{dir}/on_compile; exit 0 ;;
      gatehouse.heavy) echo run-7 ;;
      gatehouse.affected) red=$(grep -rl FAILS test) || exit 0
        for f in $red; do printf '\\n  1) test %s (T)\\n     %s:3\\n' "$(sed -n 's/.*FAILS //p' $f)" $f; done; exit 2 ;;
      gatehouse.static) if grep -rn RED lib; then exit 1; fi ;;
      gatehouse.step) echo "$GATEHOUSE_BASE" >> #{dir}/guard_base
        [ -f #{dir}/real_guards ] && ERL_LIBS=#{Path.expand("../..", Application.app_dir(:gatehouse))}/lib exec #{System.find_executable("mix")} "$@"
        if grep -rn FROZEN lib; then exit 1; fi ;;
    esac
    """)

    File.chmod!(mix, 0o755)
    {:ok, remote: remote, mix: mix, clone: clone!(dir, remote, "clone")}
  end

  @tag scenario: "landing/FR-009/S1"
  test "two of three branches land formatted and fresh, the conflicting one is named", ctx do
    lane!(ctx, "lane/one", %{
      "lib/a.ex" => "defmodule A do\n  def n, do: 1\nend\n",
      "gen.txt" => "1\n"
    })

    lane!(ctx, "lane/two", %{"lib/a.ex" => "defmodule A do\n  def n, do: 2\nend\n"})

    three =
      lane!(ctx, "lane/three", %{"lib/b.ex" => "defmodule   B do\nend\n", "gen.txt" => "3\n"})

    assert {{:error, 9}, lines} = land(ctx, ~w(lane/one lane/two lane/three))

    assert "MERGED lane/one" in lines
    assert "CONFLICT lane/two: lib/a.ex" in lines
    assert "MERGED lane/three" in lines
    assert Enum.any?(lines, &(&1 =~ ~r/^landed \w+\.\.\w+ lane\/one lane\/three$/))
    assert "prove: queued mix prepush, not waited on: run-7" in lines

    assert show(ctx, "lib/a.ex") =~ "def n, do: 1"
    assert show(ctx, "lib/b.ex") == "defmodule B do\nend\n"
    assert show(ctx, "gen.txt") == "a.ex\nb.ex\n"
    # A lane's own commit stays in main, so its lane counts as landed.
    assert GitFixture.git!(ctx.remote, ["branch", "--contains", three]) =~ "main"

    head = GitFixture.git!(ctx.remote, ["rev-parse", "main"]) |> String.trim()
    assert calls(ctx) |> List.last() =~ "gatehouse.heavy enqueue --branch main --sha #{head}"

    assert {:ok, lines} = land(ctx, ~w(lane/one lane/three))
    assert ["HELD lane/one", "HELD lane/three", "batch: nothing to land"] = Enum.take(lines, -3)
  end

  @tag scenario: "landing/FR-009/S1"
  test "a merge git could not make is red with git's word, never a conflict in no file", ctx do
    tip = lane!(ctx, "lane/one", %{"lib/b.ex" => "defmodule B do\nend\n"})
    GitFixture.git!(ctx.clone, ["config", "user.name", ""])

    assert {_, lines} = land(ctx, ~w(lane/one))

    assert "RED lane/one: merge: fatal: empty ident name (for <" <> _ =
             Enum.find(lines, &(&1 =~ "lane/one"))

    refute GitFixture.git!(ctx.remote, ["branch", "--contains", tip]) =~ "main"
  end

  @tag scenario: "landing/FR-009/S2"
  test "a main that moves while the batch is proved is merged and proved again", ctx do
    lane!(ctx, "lane/one", %{"lib/b.ex" => "defmodule B do\nend\n"})
    # The lane's tip is a merge of its own that left a stale generated file.
    lane = Path.join(ctx.tmp_dir, "one")
    GitFixture.git!(lane, ["checkout", "-q", "-b", "side", "HEAD~1"])
    GitFixture.put!(lane, "gen.txt", "1\n")
    GitFixture.commit!(lane, "side")
    GitFixture.git!(lane, ["checkout", "-q", "lane/one"])
    GitFixture.git!(lane, ["merge", "-q", "--no-ff", "--no-edit", "side"])
    GitFixture.git!(lane, ["push", "-q", "origin", "lane/one"])
    tip = GitFixture.git!(lane, ["rev-parse", "HEAD"]) |> String.trim()

    other = clone!(ctx.tmp_dir, ctx.remote, "other")
    GitFixture.put!(other, "moved.txt", "moved\n")
    GitFixture.commit!(other, "move main")

    hook = Path.join(ctx.tmp_dir, "on_compile")
    File.write!(hook, "#!/bin/sh\nrm #{hook}\ngit -C #{other} push -q origin HEAD:main\n")
    File.chmod!(hook, 0o755)

    assert {:ok, lines} = land(ctx, ~w(lane/one))

    assert Enum.any?(lines, &(&1 =~ ~r/^NOT-FF: origin\/main moved to \w+.*; merging it$/))
    assert show(ctx, "moved.txt") == "moved\n"
    assert show(ctx, "lib/b.ex") =~ "defmodule B"
    assert show(ctx, "gen.txt") == "a.ex\nb.ex\n"
    assert GitFixture.git!(ctx.remote, ["branch", "--contains", tip]) =~ "main"
    assert Enum.count(calls(ctx), &(&1 =~ "compile")) == 2
  end

  @tag scenario: "landing/FR-009/S4"
  test "a main that moved in other files is compiled again, not judged file by file", ctx do
    lane!(ctx, "lane/one", %{"lib/b.ex" => "defmodule B do\nend\n"})
    move_on_compile!(ctx, %{"docs/moved.md" => "moved\n"})

    assert {:ok, lines} = land(ctx, ~w(lane/one))

    assert "proved: the two sides share no file, so format, ash_sections, static hold" in lines
    assert show(ctx, "docs/moved.md") == "moved\n"
    assert %{"compile" => 2, "gatehouse.static" => 1, "gatehouse.step" => 2} = tally(ctx)
  end

  @tag scenario: "landing/FR-009/S4"
  test "a main that moved in a file of the batch is judged in full", ctx do
    lane!(ctx, "lane/one", %{"lib/b.ex" => "defmodule B do\nend\n"})

    move_on_compile!(ctx, %{
      "lib/b.ex" => "defmodule B do\nend\n",
      "lib/c.ex" => "defmodule C do\nend\n"
    })

    assert {:ok, lines} = land(ctx, ~w(lane/one))

    refute Enum.any?(lines, &(&1 =~ ~r/^proved:/))
    assert %{"compile" => 2, "gatehouse.static" => 2} = tally(ctx)
  end

  @tag scenario: "landing/FR-009/S5"
  test "a main that moved to the tree already proved is pushed without a second proof", ctx do
    lane!(ctx, "lane/one", %{"docs/one.md" => "one\n"})
    move_on_compile!(ctx, %{})

    assert {:ok, lines} = land(ctx, ~w(lane/one))

    assert "proved: the tree is the one proved before the merge" in lines
    assert Enum.any?(lines, &(&1 =~ ~r/^landed /))
    assert %{"compile" => 1, "gatehouse.static" => 1, "gatehouse.step" => 1} = tally(ctx)
  end

  @tag scenario: "landing/FR-009/S3"
  test "a red pushes nothing, and so does an unknown branch or a second batch", ctx do
    lane!(ctx, "lane/one", %{"lib/b.ex" => "defmodule B do\nend\n"})
    before = GitFixture.git!(ctx.remote, ["rev-parse", "main"])

    assert {{:error, 9}, lines} = land(ctx, ~w(lane/one lane/gone))
    assert "batch: no such branch: lane/gone" in lines

    lock = Path.join(ctx.clone, ".git/gatehouse/landing.lock")
    File.mkdir_p!(Path.dirname(lock))
    File.write!(lock, System.pid())
    assert {{:error, 4}, [line]} = land(ctx, ~w(lane/one))
    assert line =~ "another landing holds"
    File.rm!(lock)

    compile!(ctx, "echo boom; exit 1")
    assert {{:error, 10}, lines} = land(ctx, ~w(lane/one))
    assert ["compile: red", "boom"] = Enum.take(lines, -2)

    assert GitFixture.git!(ctx.remote, ["rev-parse", "main"]) == before
    refute Enum.any?(calls(ctx), &(&1 =~ "gatehouse.heavy"))
  end

  @tag scenario: "landing/FR-010/S1"
  test "a landing in a fresh clone sets the hooks of the clone", ctx do
    assert {_, 1} = System.cmd("git", ["config", "core.hooksPath"], cd: ctx.clone)
    lane!(ctx, "lane/one", %{"lib/b.ex" => "defmodule B do\nend\n"})

    assert {:ok, _lines} = land(ctx, ~w(lane/one))

    hooks = GitFixture.git!(ctx.clone, ["config", "core.hooksPath"]) |> String.trim()
    assert Path.expand(hooks, ctx.clone) == Gatehouse.Githooks.dir()
  end

  @tag scenario: "landing/FR-010/S2"
  test "a range the commit hook would refuse is not pushed", ctx do
    lane!(ctx, "lane/one", %{"lib/b.ex" => "# FROZEN\n"})
    before = GitFixture.git!(ctx.remote, ["rev-parse", "main"])

    assert {{:error, 21}, lines} = land(ctx, ~w(lane/one))

    assert "guards: red over the range" in lines
    assert ["deps.get --check-locked", "gatehouse.step readonly,test_integrity"] = calls(ctx)
    assert File.read!(Path.join(ctx.tmp_dir, "guard_base")) == before
    assert GitFixture.git!(ctx.remote, ["rev-parse", "main"]) == before
  end

  @tag scenario: "landing/FR-012/S1"
  test "an agent edit of a protected path stays out, and the other branch lands", ctx do
    File.touch!(Path.join(ctx.tmp_dir, "real_guards"))
    lane!(ctx, "lane/one", %{"lib/b.ex" => "defmodule B do\nend\n"})
    lane!(ctx, "lane/frozen", %{"frozen/a" => "agent\n"})

    assert {{:error, 9}, lines} = land(ctx, ~w(lane/one lane/frozen))

    assert "RED lane/frozen: guards: " <> why = Enum.find(lines, &(&1 =~ "RED lane/frozen"))
    assert why =~ "readonly: frozen/a needs a commit of the person"

    assert "guards: red over the range: readonly: frozen/a needs" <> split =
             Enum.find(lines, &(&1 =~ "one branch at a time"))

    assert split =~ "merging one branch at a time"
    assert Enum.any?(lines, &(&1 =~ ~r/^landed \w+\.\.\w+ lane\/one$/))
    refute GitFixture.git!(ctx.remote, ["ls-tree", "-r", "--name-only", "main"]) =~ "frozen/a"
  end

  @tag scenario: "landing/FR-012/S2"
  test "a person edit of a protected path lands", ctx do
    File.touch!(Path.join(ctx.tmp_dir, "real_guards"))
    lane!(ctx, "lane/frozen", %{"frozen/a" => "person\n"})
    person!(ctx, "lane/frozen", "frozen/**")

    assert {:ok, _lines} = land(ctx, ~w(lane/frozen))
    assert show(ctx, "frozen/a") == "person\n"
  end

  @tag scenario: "gates/FR-2000/S1", subject: "landing/FR-012/S2/a-derived-commit-after-it"
  test "the derived commit of a batch that holds an approved test removal lands", ctx do
    File.touch!(Path.join(ctx.tmp_dir, "real_guards"))
    main = clone!(ctx.tmp_dir, ctx.remote, "main")
    GitFixture.put!(main, "test/a_test.exs", "assert A.n() == 0\nassert A.n() < 1\n")
    GitFixture.put!(main, "contract.md", "<!-- ash-derived:start -->\nstale\n")
    GitFixture.commit!(main, "seed")
    GitFixture.git!(main, ["push", "-q", "origin", "HEAD:main"])
    lane!(ctx, "lane/one", %{"lib/b.ex" => "defmodule B do\nend\n"})
    lane!(ctx, "lane/removal", %{"test/a_test.exs" => "assert A.n() == 0\n"})
    person!(ctx, "lane/removal", "test/**")

    assert {:ok, _lines} = land(ctx, ~w(lane/one lane/removal))

    assert GitFixture.git!(ctx.remote, ["log", "-1", "--format=%s", "main"]) ==
             "Specs: regenerate Ash sections\n"

    assert show(ctx, "contract.md") =~ "current"
    assert show(ctx, "test/a_test.exs") == "assert A.n() == 0\n"
  end

  @tag scenario: "landing/FR-017/S1"
  test "a generated region of a protected page lands as its writer writes it", ctx do
    pages!(ctx)
    lane!(ctx, "lane/hand", %{"contract.md" => page("by hand"), "gen.txt" => "by hand\n"})

    assert {:ok, _lines} = land(ctx, ~w(lane/hand))

    assert show(ctx, "contract.md") == page("current")
    assert show(ctx, "gen.txt") == "a.ex\n"
  end

  @tag scenario: "landing/FR-017/S2"
  test "an edit beside the region stays out by its page, also when main moved the region", ctx do
    pages!(ctx)
    lane!(ctx, "lane/beside", %{"contract.md" => page("stale", "reworded")})
    lane!(ctx, "lane/both", %{"contract.md" => page("by hand", "reworded")})
    lane!(ctx, "lane/other", %{"frozen/a" => "agent\n"})
    lane!(ctx, "lane/one", %{"lib/b.ex" => "defmodule B do\nend\n"})
    main!(ctx, %{"contract.md" => page("stale, by main")})

    assert {{:error, 9}, lines} = land(ctx, ~w(lane/beside lane/both lane/other lane/one))

    for {lane, path} <- [beside: "contract.md", both: "contract.md", other: "frozen/a"] do
      line = Enum.find(lines, "", &(&1 =~ "RED lane/#{lane}: guards"))
      assert line =~ "readonly: #{path} needs a commit of the person"
    end

    assert Enum.any?(lines, &(&1 =~ ~r/^landed \w+\.\.\w+ lane\/one$/))
    assert show(ctx, "contract.md") == page("current, by main")
  end

  @tag scenario: "landing/FR-011/S1"
  test "a dry run answers with one line per branch and pushes nothing", ctx do
    b = "defmodule B do\n  def n, do: 1\nend\n"

    lane!(ctx, "lane/one", %{
      "lib/b.ex" => b,
      "test/test_helper.exs" => "ExUnit.start()\n",
      "test/b_test.exs" =>
        "defmodule BTest do\n  use ExUnit.Case\n  test \"n\", do: assert(B.n() == 1)\nend\n"
    })

    lane!(ctx, "lane/two", %{"lib/a.ex" => "defmodule A do\n  def n, do: 2\nend\n"})
    lane!(ctx, "lane/clash", %{"lib/a.ex" => "defmodule A do\n  def n, do: 3\nend\n"})
    lane!(ctx, "lane/red", %{"lib/red.ex" => "defmodule RED do\nend\n"})
    before = GitFixture.git!(ctx.remote, ["rev-parse", "main"])

    assert {{:error, 9}, lines} = land(ctx, ~w(--dry-run lane/one lane/two lane/clash lane/red))

    assert [
             "MERGED lane/one: 1 commits; tests test/b_test.exs",
             "MERGED lane/two: 1 commits; no test covers it",
             "CONFLICT lane/clash: lib/a.ex",
             "RED lane/red: static: red on the merged tree: lib/red.ex:1:defmodule RED do"
           ] = Enum.filter(lines, &(&1 =~ ~r/^[A-Z]+ lane/))

    assert GitFixture.git!(ctx.remote, ["rev-parse", "main"]) == before
  end

  @tag scenario: "landing/FR-011/S2"
  test "a red branch stays out and the others land", ctx do
    lane!(ctx, "lane/one", %{"lib/b.ex" => "defmodule B do\nend\n"})
    red = lane!(ctx, "lane/red", %{"lib/red.ex" => "defmodule RED do\nend\n"})
    lane!(ctx, "lane/three", %{"lib/c.ex" => "defmodule C do\nend\n"})

    assert {{:error, 9}, lines} = land(ctx, ~w(lane/one lane/red lane/three))

    assert Enum.any?(lines, &(&1 =~ "RED lane/red: static: red on the merged tree: lib/red.ex:1"))
    assert Enum.any?(lines, &(&1 =~ ~r/^landed \w+\.\.\w+ lane\/one lane\/three$/))
    refute GitFixture.git!(ctx.remote, ["branch", "--contains", red]) =~ "main"
    assert show(ctx, "gen.txt") == "0\n"
  end

  @tag scenario: "landing/FR-011/S2"
  test "a branch that breaks a writer leaves nothing in the tree of the others", ctx do
    lane!(ctx, "lane/one", %{"lib/b.ex" => "defmodule B do\nend\n", "gen.txt" => "1\n"})
    lane!(ctx, "lane/red", %{"lib/red.ex" => "# BROKEN\n"})

    assert {{:error, 9}, lines} = land(ctx, ~w(lane/one lane/red))

    assert Enum.any?(
             lines,
             &(&1 =~ ~r/^regenerate: red: the writer `mix write_gen` .*; merging one branch/)
           )

    assert "writer: no lib/red.ex table" in lines
    assert Enum.any?(lines, &(&1 =~ "RED lane/red: regenerate: red: the writer `mix write_gen`"))
    assert Enum.any?(lines, &(&1 =~ ~r/^landed \w+\.\.\w+ lane\/one$/))
    assert show(ctx, "gen.txt") == "a.ex\nb.ex\n"
  end

  @tag scenario: "landing/FR-011/S2"
  test "a compile red for the batch names its error in the split and at its branch", ctx do
    lane!(ctx, "lane/red", %{"lib/red.ex" => "defmodule Red do\nend\n"})
    lane!(ctx, "lane/one", %{"lib/b.ex" => "defmodule B do\nend\n"})

    compile!(
      ctx,
      "[ ! -f lib/red.ex ] || { echo Compiling 2 files; echo error: no n/0; exit 1; }"
    )

    assert {{:error, 9}, lines} = land(ctx, ~w(lane/red lane/one))

    assert "compile: red: error: no n/0; merging one branch at a time" in lines
    assert "Compiling 2 files" in lines
    assert "RED lane/red: compile: red: error: no n/0" in lines
    assert Enum.any?(lines, &(&1 =~ ~r/^landed \w+\.\.\w+ lane\/one$/))
  end

  @tag scenario: "landing/FR-014/S1"
  test "a step with no room ends the batch unsplit, and the next landing takes every branch",
       ctx do
    lane!(ctx, "lane/one", %{"lib/b.ex" => "defmodule B do\nend\n", "gen.txt" => "1\n"})
    lane!(ctx, "lane/two", %{"lib/c.ex" => "defmodule C do\nend\n", "api.snapshot" => "c\n"})
    before = GitFixture.git!(ctx.remote, ["rev-parse", "main"])
    full = Path.join(ctx.tmp_dir, "full")

    for {command, step} <- [
          {"deps.get", "deps"},
          {"write_gen", "regenerate"},
          {"compile", "compile"},
          {"format", "format"},
          {"gatehouse.api", "ash_sections"},
          {"gatehouse.static", "static"},
          {"gatehouse.step", "guards"}
        ] do
      File.write!(full, command)
      assert {{:error, 75}, lines} = land(ctx, ~w(lane/one lane/two)), command
      assert Enum.any?(lines, &(&1 =~ ~r/^#{step}: no verdict/)), command
      assert List.last(lines) =~ "the host is busy"
      refute Enum.any?(lines, &(&1 =~ ~r/^RED|one branch at a time/)), command
      assert GitFixture.git!(ctx.remote, ["rev-parse", "main"]) == before
    end

    File.rm!(full)
    assert {:ok, lines} = land(ctx, ~w(lane/one lane/two))
    assert Enum.any?(lines, &(&1 =~ ~r/^landed \w+\.\.\w+ lane\/one lane\/two$/))
  end

  @tag scenario: "landing/FR-014/S2"
  test "no room for one branch of a red batch names that branch red nowhere", ctx do
    lane!(ctx, "lane/one", %{"lib/b.ex" => "defmodule B do\nend\n"})
    lane!(ctx, "lane/red", %{"lib/red.ex" => "defmodule RED do\nend\n"})
    lane!(ctx, "lane/three", %{"lib/c.ex" => "defmodule C do\nend\n"})
    before = GitFixture.git!(ctx.remote, ["rev-parse", "main"])

    hook = Path.join(ctx.tmp_dir, "on_compile")

    File.write!(hook, """
    #!/bin/sh
    [ -f lib/c.ex ] && [ ! -f lib/red.ex ] && printf gatehouse.static > #{ctx.tmp_dir}/full
    """)

    File.chmod!(hook, 0o755)

    assert {{:error, 75}, lines} = land(ctx, ~w(lane/one lane/red lane/three))

    assert [red] = Enum.filter(lines, &(&1 =~ ~r/^RED/))
    assert red =~ "RED lane/red: static: red on the merged tree"
    assert Enum.any?(lines, &(&1 =~ ~r/^static: no verdict/))
    assert GitFixture.git!(ctx.remote, ["rev-parse", "main"]) == before
  end

  @tag scenario: "landing/FR-011/S3"
  test "a branch whose commits are on main under another hash is held", ctx do
    lane!(ctx, "lane/one", %{"lib/b.ex" => "defmodule B do\nend\n"})
    other = clone!(ctx.tmp_dir, ctx.remote, "other")
    GitFixture.put!(other, "moved.txt", "moved\n")
    GitFixture.commit!(other, "move main")
    GitFixture.git!(other, ["cherry-pick", "origin/lane/one"])
    GitFixture.git!(other, ["push", "-q", "origin", "HEAD:main"])

    assert {:ok, lines} = land(ctx, ~w(--dry-run lane/one))
    assert "HELD lane/one" in lines
    assert "batch: nothing to land" in lines
  end

  @tag scenario: "landing/FR-015/S1"
  test "a range without a held path lands on its tests, before its slow checks", ctx do
    main!(ctx, %{".gatehouse.exs" => settings(~s(checks_after: [unless: ["priv/**"]]))})
    lane!(ctx, "lane/one", %{"lib/a.ex" => "defmodule A do\nend\n", "test/a_test.exs" => suite()})

    assert {:ok, lines} = land(ctx, ~w(lane/one))

    assert "checks: ash_sections, static, openspec after the push, no held path in the range" in lines
    assert "tests: 1 files green" in lines

    assert %{"compile" => 1, "gatehouse.affected" => 1, "gatehouse.step" => 1} =
             tally = tally(ctx)

    refute Map.has_key?(tally, "gatehouse.static")
  end

  @tag scenario: "landing/FR-015/S2"
  test "a range with a held path passes every check in front of the push", ctx do
    main!(ctx, %{".gatehouse.exs" => settings(~s(checks_after: [unless: ["priv/**"]]))})
    lane!(ctx, "lane/one", %{"priv/one.sql" => "one\n", "lib/b.ex" => "defmodule B do\nend\n"})

    assert {:ok, lines} = land(ctx, ~w(lane/one))

    assert "checks: all in front of the push, for priv/one.sql" in lines
    assert %{"gatehouse.static" => 1} = tally(ctx)
  end

  @tag scenario: "landing/FR-016/S1"
  test "a test main already fails refuses nothing", ctx do
    main!(ctx, %{"test/a_test.exs" => suite("old")})
    lane!(ctx, "lane/one", %{"lib/a.ex" => "defmodule A do\nend\n"})

    assert {:ok, lines} = land(ctx, ~w(--run-tests lane/one))
    assert Enum.any?(lines, &(&1 =~ ~r/^tests: only 1 failures \w+ already has$/))
  end

  @tag scenario: "landing/FR-016/S2"
  test "a new red names its branch and the other one lands", ctx do
    main!(ctx, %{"test/a_test.exs" => suite("old")})
    lane!(ctx, "lane/one", %{"lib/b.ex" => "defmodule B do\nend\n"})
    red = lane!(ctx, "lane/red", %{"test/a_test.exs" => suite("new")})

    argv = ~w(--run-tests lane/one lane/red)
    assert {{:error, 9}, lines} = land(ctx, argv)

    assert Enum.any?(lines, &(&1 =~ "RED lane/red: tests: red over 1 files"))
    assert Enum.any?(lines, &(&1 =~ ~r/^landed \w+\.\.\w+ lane\/one$/))
    refute GitFixture.git!(ctx.remote, ["branch", "--contains", red]) =~ "main"
  end

  # On main, a protected page whose region a writer owns.
  defp pages!(ctx) do
    File.touch!(Path.join(ctx.tmp_dir, "real_guards"))

    main!(ctx, %{
      ".gitattributes" => "gen.txt merge=regenerate\ncontract.md merge=regenerate\n",
      ".gatehouse.exs" =>
        ~s([merge_writers: [{"gen.txt", ["write_gen"]}], readonly: ["frozen/**", "contract.md"]]\n),
      "contract.md" => page("stale")
    })
  end

  defp page(region, beside \\ "By hand."),
    do: "# Page\n\n#{beside}\n\n<!-- ash-derived:start -->\n#{region}\n<!-- ash-derived:end -->\n"

  defp settings(land),
    do: ~s([land: [prove: ["mix", "prepush"], #{land}], readonly: ["frozen/**"]]\n)

  defp suite(fails \\ nil) do
    """
    defmodule ATest do
      use ExUnit.Case
      test "a", do: assert(A) # #{if fails, do: "FAILS #{fails}"}
    end
    """
  end

  defp main!(ctx, files) do
    main = clone!(ctx.tmp_dir, ctx.remote, "main-#{System.unique_integer([:positive])}")
    for {rel, body} <- files, do: GitFixture.put!(main, rel, body)
    GitFixture.commit!(main, "main")
    GitFixture.git!(main, ["push", "-q", "origin", "HEAD:main"])
  end

  # Another landing of `files`, or of an empty commit, reaches main while the batch is compiled.
  defp move_on_compile!(ctx, files) do
    other = clone!(ctx.tmp_dir, ctx.remote, "other")
    for {rel, body} <- files, do: GitFixture.put!(other, rel, body)
    GitFixture.git!(other, ["add", "-A"])
    GitFixture.git!(other, ["commit", "-q", "--allow-empty", "-m", "move main"])
    hook = Path.join(ctx.tmp_dir, "on_compile")
    File.write!(hook, "#!/bin/sh\nrm #{hook}\ngit -C #{other} push -q origin HEAD:main\n")
    File.chmod!(hook, 0o755)
  end

  defp tally(ctx), do: ctx |> calls() |> Enum.frequencies_by(&(&1 |> String.split() |> hd()))

  defp lane!(ctx, branch, files) do
    name = Path.basename(branch)
    lane = clone!(ctx.tmp_dir, ctx.remote, name)
    GitFixture.git!(lane, ["checkout", "-q", "-b", branch])
    for {rel, body} <- files, do: GitFixture.put!(lane, rel, body)
    GitFixture.commit!(lane, name)
    GitFixture.git!(lane, ["push", "-q", "origin", branch])
    GitFixture.git!(lane, ["rev-parse", "HEAD"]) |> String.trim()
  end

  # The lane's commit, made the person's own.
  defp person!(ctx, branch, covers) do
    lane = Path.join(ctx.tmp_dir, Path.basename(branch))

    message =
      "Approve\n\nApproved-By: person\nApproval-Rule: instruction\n" <>
        "Person: P <p@example.com>\nInstruction: ok\nCovers: #{covers}"

    GitFixture.git!(lane, ~w(commit -q --amend) ++ ["--author=P <p@example.com>", "-m", message])
    GitFixture.git!(lane, ["push", "-q", "--force", "origin", branch])
  end

  # The compile step runs `script` and ends with its status.
  defp compile!(ctx, script) do
    hook = Path.join(ctx.tmp_dir, "on_compile")
    File.write!(hook, "#!/bin/sh\n#{script}\n")
    File.chmod!(hook, 0o755)
    File.write!(ctx.mix, String.replace(File.read!(ctx.mix), "; exit 0 ;;", "; exit $? ;;"))
  end

  defp clone!(dir, remote, name) do
    path = Path.join(dir, name)
    GitFixture.git!(dir, ["clone", "-q", remote, path])
    GitFixture.git!(path, ["config", "user.name", "t"])
    GitFixture.git!(path, ["config", "user.email", "t@t"])
    path
  end

  defp show(ctx, path), do: GitFixture.git!(ctx.remote, ["show", "main:" <> path])

  defp calls(ctx),
    do: ctx.tmp_dir |> Path.join("calls") |> File.read!() |> String.split("\n", trim: true)

  defp land(ctx, argv) do
    {:ok, opts} = HotfixLand.parse(argv)
    result = Config.with_scoped(:mix, ctx.mix, fn -> HotfixLand.run(ctx.clone, opts) end)
    {result, Gatehouse.LockFixture.lines() |> Enum.flat_map(&String.split(&1, "\n"))}
  end
end
