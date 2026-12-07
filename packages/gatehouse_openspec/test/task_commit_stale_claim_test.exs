defmodule Gatehouse.OpenSpec.TaskCommitStaleClaimTest do
  # guards: a claim whose holder's work already landed on the remote's main
  # blocked every later lane's task commit (coding-loop/FR-611).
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

  defp rev(root), do: git(root, ~w(rev-parse HEAD)) |> elem(0) |> String.trim()

  # Main holds Base and, when `landed?`, an old lane's commit; the claim on
  # the change names `lane/old` with that commit (or an unpushed one) as head.
  defp fixture(dir, landed?) do
    root = Path.join(dir, "repo")
    remote = Path.join(dir, "shared.git")
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q", "--bare", remote])
    config(root, [])
    change(root, @change, %{"tasks.md" => tasks(" ")})
    put(root, "openspec/changes/#{@change}/.openspec.yaml", "status: approved\n")
    git_init(root)
    commit(root, "Base")
    git(root, ["remote", "add", "server", remote])
    base = rev(root)
    git(root, ~w(checkout -q -b lane/old))
    put(root, "lib/old.ex", "defmodule Old do\nend\n")
    commit(root, "Old lane work")
    head = rev(root)
    if landed?, do: git(root, ["push", "-q", "server", "lane/old:main"])
    git(root, ~w(checkout -q main))
    if landed?, do: git(root, ["merge", "-q", "--ff-only", head])

    fields = [checkout: "/gone", head: head, base: base]
    :ok = IdClaims.claim(root, "server", @change, "lane/old", @prefix, fields)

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

  defp claim(root), do: IdClaims.info(root, "server", @change, @prefix)

  test "a claim whose head landed on main passes to the next lane", %{tmp_dir: dir} do
    root = fixture(dir, true)

    assert {_, 0} = task_commit(root)

    assert %{branch: "lane/one"} = claim(root)
  end

  test "a claim whose head is not on main refuses the commit and stays", %{tmp_dir: dir} do
    root = fixture(dir, false)

    assert {out, status} = task_commit(root)

    assert status != 0
    assert out =~ "#{@change} is claimed by lane/old on "
    assert %{branch: "lane/old"} = claim(root)
  end

  test "a lane's first claim records the base so its head differs after the commit",
       %{tmp_dir: dir} do
    root = fixture(dir, true)
    :ok = IdClaims.release(root, "server", @change, @prefix)

    assert {_, 0} = task_commit(root)

    assert %{branch: "lane/one", head: head, base: base} = claim(root)
    assert head == rev(root)
    assert base != head
  end
end
