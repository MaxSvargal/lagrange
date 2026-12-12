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

  defp handback(main, branch, files, message) do
    git(main, ["checkout", "-q", "-b", branch])
    for {path, body} <- files, do: put(main, path, body)
    commit(main, message)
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
  test "a hand-back branch deleted on origin carries nothing, though its tracking ref stays", ctx do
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
end
