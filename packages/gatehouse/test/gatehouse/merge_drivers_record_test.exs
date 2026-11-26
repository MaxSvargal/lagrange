defmodule Gatehouse.MergeDriversRecordTest do
  @moduledoc """
  `coding-loop/FR-961/S1` -- the record of the side that changed the tree is kept.
  `coding-loop/FR-961/S2` -- the record of the moved base is kept.
  `coding-loop/FR-961/S3` -- both sides changed the tree: ours is kept and names no merged tree.
  `coding-loop/FR-961/S5` -- the install command registers the driver.
  """
  # protects: coding-loop/FR-961
  use ExUnit.Case, async: true

  alias Gatehouse.MergeDrivers
  alias Gatehouse.MergeDrivers.Record

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @record "openspec/changes/c/rehearsal.txt"
  @attributes "openspec/changes/*/rehearsal.txt merge=record record-tree=lib\n"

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

  defp commit(repo, files) do
    for {rel, text} <- files, do: put(repo, rel, text)
    git!(repo, ["add", "-A"])
    git!(repo, ["commit", "-q", "-m", "step"])
  end

  # A record of the tree of `lib` the working tree holds now.
  defp rehearse(repo, cli) do
    git!(repo, ["add", "-A"])
    tree = git!(repo, ["rev-parse", "HEAD:lib"])
    put(repo, @record, "cli: #{cli}\ntree: #{tree}\noutcome: converged\n")
    commit(repo, %{})
    tree
  end

  defp repo(dir) do
    repo = Path.join(dir, "repo")
    File.mkdir_p!(repo)
    git!(repo, ~w(init -q -b main))
    put(repo, ".gitattributes", @attributes)
    commit(repo, %{"lib/a.ex" => "a\n", @record => "cli: 0\ntree: none\noutcome: converged\n"})
    MergeDrivers.register(repo, Path.expand("../../priv/tasks_merge.exs", __DIR__))
    repo
  end

  defp merge(repo, branch) do
    assert {_, 0} = git(repo, ["merge", "-q", "--no-edit", branch])
    assert git!(repo, ["diff", "--name-only", "--diff-filter=U"]) == ""
    text = File.read!(Path.join(repo, @record))
    {text, Record.tree(text), git!(repo, ["rev-parse", "HEAD:lib"])}
  end

  @tag scenario: "coding-loop/FR-961/S1"
  test "the record of the side that changed the tree is kept", %{tmp_dir: dir} do
    repo = repo(dir)
    git!(repo, ~w(switch -q -c lane))
    commit(repo, %{"lib/a.ex" => "a lane\n"})
    lane = rehearse(repo, "lane")
    git!(repo, ~w(switch -q main))
    rehearse(repo, "main")

    {text, recorded, merged} = merge(repo, "lane")
    assert recorded == lane
    assert recorded == merged
    assert text =~ "cli: lane"
  end

  @tag scenario: "coding-loop/FR-961/S2"
  test "the record of the moved base is kept when the lane left the tree alone", %{tmp_dir: dir} do
    repo = repo(dir)
    git!(repo, ~w(switch -q -c lane))
    rehearse(repo, "lane")
    git!(repo, ~w(switch -q main))
    commit(repo, %{"lib/a.ex" => "a main\n"})
    main = rehearse(repo, "main")

    {text, recorded, merged} = merge(repo, "lane")
    assert recorded == main
    assert recorded == merged
    assert text =~ "cli: main"

    git!(repo, ["reset", "-q", "--hard", "HEAD~1"])
    git!(repo, ~w(switch -q lane))
    {text, recorded, merged} = merge(repo, "main")
    assert recorded == merged
    assert text =~ "cli: main"
  end

  @tag scenario: "coding-loop/FR-961/S3"
  test "both sides changed the tree: no conflict, ours kept, no merged tree named", %{
    tmp_dir: dir
  } do
    repo = repo(dir)
    git!(repo, ~w(switch -q -c lane))
    commit(repo, %{"lib/b.ex" => "b\n"})
    rehearse(repo, "lane")
    git!(repo, ~w(switch -q main))
    commit(repo, %{"lib/a.ex" => "a main\n"})
    rehearse(repo, "main")

    {text, recorded, merged} = merge(repo, "lane")
    assert text =~ "cli: main"
    refute recorded == merged
  end

  @tag scenario: "coding-loop/FR-961/S3"
  test "with no other commit named the driver keeps ours" do
    ours = "tree: o\n"
    assert Record.pick(ours, "tree: t\n", nil) == ours
    assert Record.pick(ours, "tree: t\n", "t") == "tree: t\n"
    assert Record.pick(ours, "tree: o\n", "o") == ours
    assert Record.pick(ours, "no tree\n", "x") == ours
  end

  @tag scenario: "coding-loop/FR-961/S5"
  test "the install command registers the record driver", %{tmp_dir: dir} do
    repo = repo(dir)
    driver = git!(repo, ~w(config merge.record.driver))
    assert driver =~ "priv/record_merge.exs %O %A %B %P"
    assert File.exists?(String.split(driver) |> Enum.at(1))
  end
end
