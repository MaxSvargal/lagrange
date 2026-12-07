defmodule Gatehouse.OpenSpec.TaskCommitClaimTest do
  # protects: coding-loop/FR-515 a task commit of an approved change takes
  # the change's claim for its branch, and refuses with nothing committed
  # when another branch holds it.
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.IdClaims

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @change "add-a-profile-reader"
  @tasks "openspec/changes/#{@change}/tasks.md"
  @prefix "refs/claims/"

  defp tasks(box),
    do: """
    ## 2. Profiles

    - [#{box}] 2.1 Add the profile reader
      Verify: the reader test passes.
    """

  # A repository with a fixture claims remote `server`, the change at
  # `status`, a lane branch `lane/one` made as `git worktree add` makes it,
  # and 2.1 staged as ticked.
  defp fixture(dir, status) do
    root = Path.join(dir, "repo")
    remote = Path.join(dir, "shared.git")
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q", "--bare", remote])
    config(root, [])
    change(root, @change, %{"tasks.md" => tasks(" ")})
    put(root, "openspec/changes/#{@change}/.openspec.yaml", "status: #{status}\n")
    git_init(root)
    commit(root, "Base")
    git(root, ["remote", "add", "server", remote])
    git(root, ~w(checkout -q -b lane/one))
    put(root, "lib/profile.ex", "defmodule Profile do\nend\n")
    put(root, @tasks, tasks("x"))
    git(root, ["add", "lib/profile.ex", @tasks])
    root
  end

  defp task_commit(root) do
    run =
      ~s|File.cd!(System.fetch_env!("FIXTURE_ROOT")); | <>
        ~s|Mix.Task.run("gatehouse.openspec.task_commit", #{inspect([@change, "2.1"])})|

    System.cmd("mix", ["run", "--no-start", "--no-compile", "--no-deps-check", "-e", run],
      cd: Path.expand("..", __DIR__),
      env:
        Gatehouse.Tests.ChildEnv.env([
          {"FIXTURE_ROOT", root},
          {"MIX_ENV", "test"},
          {"GATEHOUSE_BASE", nil}
        ]),
      stderr_to_stdout: true
    )
  end

  defp subjects(root) do
    {out, 0} = System.cmd("git", ~w(log --format=%s), cd: root)
    String.split(out, "\n", trim: true)
  end

  defp claim(root), do: IdClaims.info(root, "server", @change, @prefix)

  @tag scenario: "coding-loop/FR-515/S1"
  test "a lane's first task commit claims the change for its branch", %{tmp_dir: dir} do
    root = fixture(dir, "approved")
    assert claim(root) == nil

    assert {_, 0} = task_commit(root)

    assert %{branch: "lane/one"} = claim(root)
    assert length(subjects(root)) == 2
  end

  @tag scenario: "coding-loop/FR-515/S2"
  test "a change a loop holds elsewhere refuses the commit and names the holder",
       %{tmp_dir: dir} do
    root = fixture(dir, "approved")
    assert :ok = IdClaims.claim(root, "server", @change, "loop/other", @prefix)

    assert {out, status} = task_commit(root)

    assert status != 0
    assert out =~ "#{@change} is claimed by loop/other on "
    assert out =~ "nothing was committed"
    assert subjects(root) == ["Base"]
    assert %{branch: "loop/other"} = claim(root)
  end

  @tag scenario: "coding-loop/FR-515/S3"
  test "a claim the branch already holds is kept and the commit is made", %{tmp_dir: dir} do
    root = fixture(dir, "approved")
    assert :ok = IdClaims.claim(root, "server", @change, "lane/one", @prefix)
    before = claim(root)

    assert {_, 0} = task_commit(root)

    assert %{branch: "lane/one", host: host, root: checkout} = claim(root)
    assert {host, checkout} == {before.host, before.root}
    assert length(subjects(root)) == 2
  end

  @tag scenario: "coding-loop/FR-515/S4"
  test "a draft change takes no claim and the commit is made", %{tmp_dir: dir} do
    root = fixture(dir, "draft")

    assert {_, 0} = task_commit(root)

    assert claim(root) == nil
    assert length(subjects(root)) == 2
  end
end
