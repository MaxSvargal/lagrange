defmodule Gatehouse.PassImportTest do
  @moduledoc "A pass proven in another checkout is imported (`testing/FR-1111`)."
  use ExUnit.Case, async: true
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Gatehouse.{Gates, PassImport}

  @remote %{target: "builder", path: "/srv/checkout"}

  setup %{tmp_dir: repo} do
    git = &System.cmd("git", ["-c", "user.email=t@t", "-c", "user.name=T" | &1], cd: repo)
    File.write!(Path.join(repo, ".gitignore"), "_build/\n")
    File.write!(Path.join(repo, "a.txt"), "a\n")
    for args <- [~w(init -b main -q), ~w(add -A), ~w(commit -q -m a)], do: {_, 0} = git.(args)
    {head, 0} = git.(~w(rev-parse HEAD))
    {tree, 0} = git.(~w(rev-parse HEAD^{tree}))
    %{head: String.trim(head), tree: String.trim(tree)}
  end

  defp remote_with(text),
    do: fn "builder", "/srv/checkout/_build/prepush.passed" -> {:ok, text} end

  defp import_pass(repo, head, runner),
    do: PassImport.import_pass("prepush", head, @remote, repo, runner: runner)

  @tag scenario: "testing/FR-1111/S1"
  test "a remote pass of this tree is written with its source and the hook accepts it", %{
    tmp_dir: repo,
    head: head,
    tree: tree
  } do
    refute Gates.passed?(:prepush, head, repo)

    runner = remote_with("prepush\t#{String.duplicate("a", 40)}\tx\nprepush\t#{head}\t#{tree}\n")
    assert {:ok, message} = import_pass(repo, head, runner)
    assert message =~ "builder"

    assert File.read!(Gates.ledger(:prepush, repo)) ==
             "prepush\t#{head}\t#{tree}\tfrom:builder\n"

    assert Gates.passed?(:prepush, head, repo)
  end

  @tag scenario: "testing/FR-1111/S1"
  test "no line for the commit and an ssh failure are refused and write nothing", %{
    tmp_dir: repo,
    head: head
  } do
    other = "prepush\t#{String.duplicate("b", 40)}\t#{String.duplicate("c", 40)}\n"
    assert {:error, none} = import_pass(repo, head, remote_with(other))
    assert none =~ "no prepush pass for #{head}"

    assert {:error, failed} = import_pass(repo, head, fn _, _ -> {:error, "ssh exited 255"} end)
    assert failed =~ "ssh exited 255"

    refute File.exists?(Gates.ledger(:prepush, repo))
  end

  @tag scenario: "testing/FR-1111/S2"
  test "a remote row with another tree is refused", %{tmp_dir: repo, head: head} do
    wrong = remote_with("prepush\t#{head}\t#{String.duplicate("d", 40)}\n")

    assert {:error, message} = import_pass(repo, head, wrong)
    assert message =~ "another tree"
    refute File.exists?(Gates.ledger(:prepush, repo))
    refute Gates.passed?(:prepush, head, repo)
  end

  @tag scenario: "testing/FR-1111/S3"
  test "a tracked change in the local tree is refused before ssh runs", %{
    tmp_dir: repo,
    head: head,
    tree: tree
  } do
    File.write!(Path.join(repo, "a.txt"), "dirty\n")
    runner = fn _, _ -> flunk("the remote was read") end

    assert {:error, message} = import_pass(repo, head, runner)
    assert message =~ "not clean"
    refute File.exists?(Gates.ledger(:prepush, repo))

    assert {:error, _} = import_pass(repo, head, remote_with("prepush\t#{head}\t#{tree}\n"))
  end

  @tag scenario: "testing/FR-1111/S4"
  test "a record of three columns and one of four both pass", %{
    tmp_dir: repo,
    head: head,
    tree: tree
  } do
    File.mkdir_p!(Path.join(repo, "_build"))
    File.write!(Gates.ledger(:prepush, repo), "prepush\t#{head}\t#{tree}\n")
    assert Gates.passed?(:prepush, head, repo)

    File.write!(Gates.ledger(:prepush, repo), "prepush\t#{head}\t#{tree}\tfrom:builder\n")
    assert Gates.passed?(:prepush, head, repo)
  end

  test "a remote spec splits at the first colon and refuses an option as a target" do
    assert PassImport.parse_remote("builder:/srv/x") ==
             {:ok, %{target: "builder", path: "/srv/x"}}

    assert PassImport.parse_remote("-oProxyCommand=x:/p") == :error
    assert PassImport.parse_remote("nohost") == :error
  end
end
