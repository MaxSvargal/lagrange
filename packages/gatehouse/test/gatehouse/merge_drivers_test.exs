defmodule Gatehouse.MergeDriversTest do
  @moduledoc """
  `coding-loop/FR-358/S1` -- ticks on both sides of a `tasks.md` merge both kept.
  `coding-loop/FR-358/S2` -- a reworded task still conflicts.
  `coding-loop/FR-358/S3` -- a generated snapshot is its writer's output on the merged tree.
  """
  # protects: coding-loop/FR-358
  use ExUnit.Case, async: true

  alias Gatehouse.MergeDrivers
  alias Gatehouse.PackageSurface.Api

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tasks "openspec/changes/c/tasks.md"

  defp git(repo, args) do
    System.cmd("git", ["-c", "user.email=t@t", "-c", "user.name=T" | args],
      cd: repo,
      stderr_to_stdout: true
    )
  end

  defp git!(repo, args) do
    {out, 0} = git(repo, args)
    String.trim(out)
  end

  defp put(repo, rel, text) do
    path = Path.join(repo, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, text)
  end

  defp commit(repo, branch, files) do
    git!(repo, ["switch", "-q", "-C", branch, "main"])
    for {rel, text} <- files, do: put(repo, rel, text)
    git!(repo, ["add", "-A"])
    git!(repo, ["commit", "-q", "-m", branch])
  end

  defp repo(repo, attributes, files) do
    git!(repo, ~w(init -q -b main))
    put(repo, ".gitattributes", attributes)
    for {rel, text} <- files, do: put(repo, rel, text)
    git!(repo, ["add", "-A"])
    git!(repo, ["commit", "-q", "-m", "base"])

    ebin = Path.dirname(:code.which(MergeDrivers))
    script = Path.expand("../../priv/tasks_merge.exs", __DIR__)
    MergeDrivers.register(repo, script)
    git!(repo, ["config", "merge.tasks.driver", "elixir -pa #{ebin} #{script} %O %A %B %P %L"])
    repo
  end

  defp tasks(one, two) do
    "## 1. Work\n\n- [#{one}] 1.1 Write the first test\n- [#{two}] 1.2 Write the second test\n"
  end

  @tag scenario: "coding-loop/FR-358/S1"
  test "a tick on each side keeps both ticks", %{tmp_dir: dir} do
    repo = repo(dir, "#{@tasks} merge=tasks\n", %{@tasks => tasks(" ", " ")})
    commit(repo, "a", %{@tasks => tasks("x", " ")})
    commit(repo, "b", %{@tasks => tasks(" ", "x")})

    assert {_, 0} = git(repo, ~w(merge -q --no-edit a))
    assert git!(repo, ["diff", "--name-only", "--diff-filter=U"]) == ""
    assert File.read!(Path.join(repo, @tasks)) == tasks("x", "x")
  end

  @tag scenario: "coding-loop/FR-358/S2"
  test "a task reworded on both sides stays in conflict", %{tmp_dir: dir} do
    repo = repo(dir, "#{@tasks} merge=tasks\n", %{@tasks => tasks(" ", " ")})
    commit(repo, "a", %{@tasks => String.replace(tasks("x", " "), "first test", "first tests")})
    commit(repo, "b", %{@tasks => String.replace(tasks(" ", " "), "first test", "one test")})

    assert {_, status} = git(repo, ~w(merge -q --no-edit a))
    assert status != 0
    assert git!(repo, ["diff", "--name-only", "--diff-filter=U"]) == @tasks
    text = File.read!(Path.join(repo, @tasks))
    assert text =~ "<<<<<<<"
    assert text =~ "first tests"
    assert text =~ "one test"
  end

  @tag scenario: "coding-loop/FR-358/S2"
  test "the driver keeps the ticked side only for a line that differs in its box alone" do
    base = tasks(" ", " ")
    assert MergeDrivers.tasks(base, tasks("x", " "), tasks(" ", "x")) == {:ok, tasks("x", "x")}

    reworded = String.replace(tasks("x", " "), "first", "1st")
    assert {:conflict, text} = MergeDrivers.tasks(base, reworded, tasks(" ", "x"))
    assert text =~ "<<<<<<< ours"
    assert text =~ "1st"
  end

  @tag scenario: "coding-loop/FR-358/S1"
  test "a tick that adds its notes under the task merges with a tick on the next task" do
    base = tasks(" ", " ")
    ours = String.replace(tasks("x", " "), "first test\n", "first test\n  Fault-injection: a\n")
    theirs = String.replace(tasks(" ", "x"), "second test\n", "second test\n  Caught-by: b\n")

    assert MergeDrivers.tasks(base, ours, theirs) ==
             {:ok,
              "## 1. Work\n\n- [x] 1.1 Write the first test\n  Fault-injection: a\n" <>
                "- [x] 1.2 Write the second test\n  Caught-by: b\n"}
  end

  @tag scenario: "coding-loop/FR-358/S2"
  test "a task ticked on both sides with different notes stays in conflict" do
    base = tasks(" ", " ")
    ours = String.replace(tasks("x", " "), "first test\n", "first test\n  Note: a\n")
    theirs = String.replace(tasks("x", " "), "first test\n", "first test\n  Note: b\n")

    assert {:conflict, text} = MergeDrivers.tasks(base, ours, theirs)
    assert text =~ "Note: a" and text =~ "Note: b"
  end

  defp source(funs) do
    """
    defmodule Pkg.Api do
      @moduledoc "The API."
      @moduledoc tier: :public
    #{Enum.map_join(funs, "\n", &"  def #{&1}, do: :ok")}
    end
    """
  end

  @tag scenario: "coding-loop/FR-358/S3"
  test "a snapshot both sides changed is its writer's output on the merged tree", %{
    tmp_dir: dir
  } do
    pkg = Path.join(dir, "pkg")
    File.mkdir_p!(Path.join(pkg, "lib"))
    File.write!(Path.join(pkg, "lib/one.ex"), source(["base"]))
    base_snapshot = Api.render(pkg)

    repo =
      repo(dir, "pkg/api.snapshot merge=regenerate\n", %{"pkg/api.snapshot" => base_snapshot})

    File.write!(Path.join(pkg, "lib/one.ex"), source(["base", "left"]))
    left = Api.render(pkg)
    commit(repo, "a", %{"pkg/lib/one.ex" => source(["base", "left"]), "pkg/api.snapshot" => left})

    two =
      "defmodule Pkg.Two do\n  @moduledoc \"Two.\"\n  @moduledoc tier: :public\n  def right, do: :ok\nend\n"

    commit(repo, "b", %{"pkg/lib/one.ex" => source(["base"]), "pkg/lib/two.ex" => two})
    put(repo, "pkg/api.snapshot", Api.render(pkg))
    git!(repo, ["commit", "-q", "-a", "-m", "snapshot"])
    before = git!(repo, ~w(rev-parse HEAD))

    assert {_, 0} = git(repo, ~w(merge -q --no-edit a))
    assert MergeDrivers.regenerate(repo, before) == :ok

    merged = File.read!(Path.join(repo, "pkg/api.snapshot"))
    assert merged == Api.render(pkg)
    assert merged =~ "Pkg.Api.left/0"
    assert merged =~ "Pkg.Two.right/0"
    assert git!(repo, ~w(status --porcelain)) == ""
    assert length(String.split(git!(repo, ~w(rev-list --parents -n 1 HEAD)))) == 3
  end

  @tag scenario: "coding-loop/FR-358/S3"
  test "a regenerate path with no writer fails naming it", %{tmp_dir: dir} do
    repo = repo(dir, "gen.txt merge=regenerate\n", %{"gen.txt" => "a\n"})
    before = git!(repo, ~w(rev-parse HEAD))
    commit(repo, "a", %{"gen.txt" => "b\n"})

    assert {:error, message} = MergeDrivers.regenerate(repo, before)
    assert message =~ "gen.txt"
  end
end
