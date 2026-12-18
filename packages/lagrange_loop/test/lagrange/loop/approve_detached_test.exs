# protects: coding-loop/FR-730 an approval on a detached HEAD lands on a named, pushed branch
# protects: coding-loop/FR-732 approve refuses on a detached HEAD it cannot push from
# protects: coding-loop/FR-10193 approve in a watch's root commits in its own work checkout, pushes and removes it
defmodule Lagrange.Loop.ApproveDetachedTest do
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Store.Item

  @openspec "[proposed_contract: \"proposed/contract.yaml\", validate: [\"true\"]]"
  @proposal "# c1\n\nAdds a reorder level to App.Stock.Item in the stock app.\n"
  @req "x/FR-#{100 + 1}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a reorder level

  The stock app SHALL keep a reorder level per item.

  #### Scenario: a level {##{@req}/S1}
  - **WHEN** an item is saved with a level
  - **THEN** the level is kept
  """

  defp fixture(dir, opts \\ []) do
    repo!(dir, %{"c1" => unplanned("status: draft\n")},
      base: opts[:base],
      openspec: @openspec,
      files:
        Map.merge(
          %{
            "openspec/changes/c1/proposal.md" => @proposal,
            "openspec/changes/c1/specs/x/spec.md" => @spec_text
          },
          plan_files("c1", ["1.1 Do the work {tokens: 1000}"], contract_of([], ["stock"]))
        )
    )
  end

  defp bare!(root, dir, name) do
    bare = Path.join(dir, name <> ".git")
    git!(root, ["init", "-q", "--bare", bare])
    git!(root, ["remote", "add", name, bare])
    git!(root, ["push", "-q", name, "main"])
    git!(root, ["fetch", "-q", name])
    bare
  end

  defp approve(root, names) do
    File.cd!(root, fn ->
      capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(["approve" | names]) end)
    end)
  end

  defp approve_error(root, names) do
    File.cd!(root, fn ->
      {error, out} =
        with_io(fn ->
          try do
            Mix.Tasks.Lagrange.Loop.run(["approve" | names])
            nil
          rescue
            e in Mix.Error -> e
          end
        end)

      {error, out}
    end)
  end

  defp decided(change) do
    Item
    |> Ash.read!()
    |> Enum.filter(&(&1.kind == "approval" and &1.change == change and &1.decision != nil))
  end

  defp head(root), do: git!(root, ["rev-parse", "HEAD"])
  defp detached?(root), do: match?({:error, _}, git(root, ["symbolic-ref", "-q", "HEAD"]))
  defp clean?(root), do: git!(root, ["status", "--porcelain"]) == ""

  @tag scenario: "coding-loop/FR-732/S1"
  test "no remote, nothing written", %{dir: dir} do
    root = fixture(dir)
    git!(root, ["checkout", "-q", "--detach", "main"])
    was = head(root)

    {error, _out} = approve_error(root, ["c1"])

    assert %Mix.Error{message: message} = error
    assert message =~ "HEAD is detached at #{String.slice(was, 0, 12)}"
    assert message =~ "names no remote"
    assert message =~ "mix lagrange.loop approve c1"
    assert head(root) == was
    assert detached?(root)
    assert clean?(root)
    assert meta(root, "c1") =~ "status: draft"
    assert decided("c1") == []
  end

  @tag scenario: "coding-loop/FR-730/S1"
  test "a detached approval is pushed and the checkout goes back", %{dir: dir} do
    root = fixture(dir, base: "origin/main")
    bare = bare!(root, dir, "origin")
    git!(root, ["checkout", "-q", "--detach", "origin/main"])
    was = head(root)

    out = approve(root, ["c1"])

    [_, commit] = Regex.run(~r/approved: c1 in ([0-9a-f]{40})/, out)
    branch = "approve/" <> String.slice(commit, 0, 8)

    assert commit(bare, "refs/heads/" <> branch) == commit
    assert git!(bare, ["show", "#{commit}:openspec/changes/c1/.openspec.yaml"]) =~ "approved"
    assert head(root) == was
    assert detached?(root)
    assert clean?(root)
    assert out =~ "pushed: #{branch} to origin"
    assert out =~ "mix gatehouse.land enqueue #{branch} --change c1"
  end

  @tag scenario: "coding-loop/FR-730/S2"
  test "a failed push keeps the commit on a local branch", %{dir: dir} do
    root = fixture(dir, base: "origin/main")
    bare = bare!(root, dir, "origin")
    hook = Path.join([bare, "hooks", "pre-receive"])
    File.write!(hook, "#!/bin/sh\nexit 1\n")
    File.chmod!(hook, 0o755)
    git!(root, ["checkout", "-q", "--detach", "origin/main"])
    was = head(root)

    {error, out} = approve_error(root, ["c1"])

    assert %Mix.Error{message: message} = error
    [_, commit] = Regex.run(~r/approved: c1 in ([0-9a-f]{40})/, out)
    branch = "approve/" <> String.slice(commit, 0, 8)

    assert commit(root, "refs/heads/" <> branch) == commit
    assert commit(bare, "refs/heads/" <> branch) == nil
    assert head(root) == was
    assert detached?(root)
    assert [%{decision: "approve"}] = decided("c1")
    assert message =~ "git push origin #{branch}:refs/heads/#{branch}"
  end

  @tag scenario: "coding-loop/FR-730/S3"
  test "a checkout on a branch commits as before", %{dir: dir} do
    root = fixture(dir, base: "origin/main")
    bare = bare!(root, dir, "origin")
    remote_main = commit(bare, "refs/heads/main")
    git!(root, ["checkout", "-q", "-b", "topic"])
    was = head(root)

    approve(root, ["c1"])

    assert git!(root, ["symbolic-ref", "--short", "HEAD"]) == "topic"
    assert git!(root, ["rev-parse", "topic^"]) == was
    assert meta(root, "c1") =~ "status: approved"
    assert git!(root, ["branch", "--list", "approve/*"]) == ""
    assert git!(bare, ["for-each-ref", "--format=%(refname)"]) == "refs/heads/main"
    assert commit(bare, "refs/heads/main") == remote_main
  end

  @tag scenario: "coding-loop/FR-732/S2"
  test "a base branch with an upstream pushes to its remote", %{dir: dir} do
    root = fixture(dir)
    bare = bare!(root, dir, "server")
    git!(root, ["branch", "-q", "--set-upstream-to=server/main", "main"])
    git!(root, ["checkout", "-q", "--detach", "main"])

    out = approve(root, ["c1"])

    [_, commit] = Regex.run(~r/approved: c1 in ([0-9a-f]{40})/, out)
    branch = "approve/" <> String.slice(commit, 0, 8)

    assert commit(bare, "refs/heads/" <> branch) == commit
    assert out =~ "pushed: #{branch} to server"
  end

  @tag scenario: "coding-loop/FR-10193/S1"
  # 178 on 2026-12-18: `approve --by orchestrator` in the watch root refused,
  # and the orchestrator prepared a work checkout by hand.
  test "in a watch's root the approval is pushed from a checkout it removes", %{dir: dir} do
    root = fixture(dir, base: "origin/main")
    bare = bare!(root, dir, "origin")
    :ok = Lagrange.Loop.Watch.mark_root(root)
    was = head(root)

    out = approve(root, ["c1"])

    [_, commit] = Regex.run(~r/approved: c1 in ([0-9a-f]{40})/, out)
    branch = "approve/" <> String.slice(commit, 0, 8)

    assert commit(bare, "refs/heads/" <> branch) == commit
    assert git!(bare, ["show", "#{commit}:openspec/changes/c1/.openspec.yaml"]) =~ "approved"
    assert head(root) == was
    assert clean?(root)
    assert [_] = String.split(git!(root, ["worktree", "list", "--porcelain"]), "\n\n", trim: true)
    assert [%{decision: "approve"}] = decided("c1")
  end
end
