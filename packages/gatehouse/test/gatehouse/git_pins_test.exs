defmodule Gatehouse.GitPinsTest do
  use ExUnit.Case, async: true

  alias Gatehouse.GitPins

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @today ~D[2026-11-05]
  @table "pins.tsv"

  defp git!(dir, args) do
    identity = ["-c", "user.name=Scratch", "-c", "user.email=scratch@example.com"]
    {out, 0} = System.cmd("git", identity ++ args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end

  defp commit!(repo, name) do
    File.write!(Path.join(repo, name), name)
    git!(repo, ["add", "-A"])
    git!(repo, ["commit", "-q", "-m", name])
    git!(repo, ["rev-parse", "HEAD"])
  end

  # A remote whose `main` holds one commit tagged `v1.0.0` and whose
  # `sandbox-gateway` holds one more, tagged `v1.1.0` unless `side_tag: false`:
  # `{remote, main_ref, side_ref}`.
  defp remote!(tmp, opts \\ []) do
    remote = Path.join(tmp, "remote")
    File.mkdir_p!(remote)
    git!(remote, ["init", "-q", "-b", "main"])
    main = commit!(remote, "base")
    git!(remote, ["tag", "v1.0.0"])
    git!(remote, ["checkout", "-q", "-b", "sandbox-gateway"])
    side = commit!(remote, "gateway")
    if Keyword.get(opts, :side_tag, true), do: git!(remote, ["tag", "v1.1.0"])
    git!(remote, ["checkout", "-q", "main"])
    {remote, main, side}
  end

  defp project!(tmp, remote, ref, rows) do
    root = Path.join(tmp, "root")
    File.mkdir_p!(root)

    File.write!(
      Path.join(root, "mix.lock"),
      ~s(%{\n  "ex_sandbox": {:git, "#{remote}", "#{ref}", []},\n}\n)
    )

    File.write!(Path.join(root, @table), "# dependency\tbranch\n" <> rows)
    root
  end

  @tag scenario: "platform/FR-109/S1"
  test "platform/FR-109/S1 a ref on a side branch only fails naming the branch that holds it",
       %{tmp_dir: tmp} do
    {remote, _main, side} = remote!(tmp)
    root = project!(tmp, remote, side, "ex_sandbox\tmain\n")

    assert %{failing: [line], debt: []} = GitPins.check(root, @table, @today)
    assert line =~ "ex_sandbox"
    assert line =~ String.slice(side, 0, 8)
    assert line =~ "held by: sandbox-gateway"
  end

  @tag scenario: "platform/FR-109/S2"
  test "platform/FR-109/S2 a side branch with an owner and a later end is reported debt",
       %{tmp_dir: tmp} do
    {remote, _main, side} = remote!(tmp)

    root =
      project!(
        tmp,
        remote,
        side,
        "ex_sandbox\tsandbox-gateway  # owner: @ana until: 2026-12-01\n"
      )

    assert %{failing: [], debt: [line]} = GitPins.check(root, @table, @today)
    assert line =~ "sits on sandbox-gateway, not main"
    assert line =~ "@ana until 2026-12-01"

    assert %{failing: [ended]} = GitPins.check(root, @table, ~D[2026-12-02])
    assert ended =~ "ended on 2026-12-01"
  end

  test "a side branch row without an owner and end date fails", %{tmp_dir: tmp} do
    {remote, _main, side} = remote!(tmp)
    root = project!(tmp, remote, side, "ex_sandbox\tsandbox-gateway\n")

    assert %{failing: [line]} = GitPins.check(root, @table, @today)
    assert line =~ "names no owner and end date"
  end

  @tag scenario: "platform/FR-109/S3"
  test "platform/FR-109/S3 a ref on the release branch passes", %{tmp_dir: tmp} do
    {remote, main, _side} = remote!(tmp)
    root = project!(tmp, remote, main, "ex_sandbox\tmain\n")

    assert GitPins.check(root, @table, @today) == %{failing: [], debt: []}
  end

  test "a git dependency without a row fails", %{tmp_dir: tmp} do
    {remote, main, _side} = remote!(tmp)
    root = project!(tmp, remote, main, "")

    assert %{failing: [line]} = GitPins.check(root, @table, @today)
    assert line =~ "ex_sandbox: #{String.slice(main, 0, 8)} has no pin row"
  end

  test "an unreachable remote fails naming it", %{tmp_dir: tmp} do
    missing = Path.join(tmp, "nowhere")
    root = project!(tmp, missing, String.duplicate("a", 40), "ex_sandbox\tmain\n")

    assert %{failing: [line]} = GitPins.check(root, @table, @today)
    assert line =~ "ex_sandbox: cannot fetch #{missing}"
  end

  @side_debt "ex_sandbox\tsandbox-gateway  # owner: @ana until: 2026-12-01\n"

  @tag scenario: "platform/FR-129/S1"
  test "platform/FR-129/S1 an untagged ref fails naming the newest tag on the row's branch",
       %{tmp_dir: tmp} do
    {remote, _main, side} = remote!(tmp, side_tag: false)
    root = project!(tmp, remote, side, @side_debt)

    assert %{failing: [line]} = GitPins.check(root, @table, @today)
    assert line =~ "ex_sandbox: #{String.slice(side, 0, 8)} sits in no release tag"
    assert line =~ "the newest on sandbox-gateway is v1.0.0"
  end

  @tag scenario: "platform/FR-129/S2"
  test "platform/FR-129/S2 a tag on main cut without the pinned commit does not count",
       %{tmp_dir: tmp} do
    {remote, _main, side} = remote!(tmp, side_tag: false)
    commit!(remote, "release")
    git!(remote, ["tag", "v1.2.0"])
    root = project!(tmp, remote, side, @side_debt)

    assert %{failing: [line]} = GitPins.check(root, @table, @today)
    assert line =~ "sits in no release tag"
    refute line =~ "v1.2.0"
  end

  @tag scenario: "platform/FR-129/S3"
  test "platform/FR-129/S3 a ref a release tag holds passes", %{tmp_dir: tmp} do
    {remote, _main, side} = remote!(tmp)
    git!(remote, ["checkout", "-q", "sandbox-gateway"])
    commit!(remote, "later")
    git!(remote, ["tag", "-d", "v1.1.0"])
    git!(remote, ["tag", "v1.1.0"])
    git!(remote, ["checkout", "-q", "main"])
    root = project!(tmp, remote, side, @side_debt)

    assert %{failing: [], debt: [_branch_debt]} = GitPins.check(root, @table, @today)
  end

  @tag scenario: "platform/FR-129/S4"
  test "platform/FR-129/S4 a waived tag with a later end is reported debt", %{tmp_dir: tmp} do
    {remote, _main, side} = remote!(tmp, side_tag: false)

    root =
      project!(
        tmp,
        remote,
        side,
        "ex_sandbox\tsandbox-gateway\ttag: none  # owner: @ana until: 2026-12-01\n"
      )

    assert %{failing: [], debt: [_branch, waived]} = GitPins.check(root, @table, @today)
    assert waived =~ "sits in no release tag (waived), debt of @ana until 2026-12-01"

    assert %{failing: [_, _]} = GitPins.check(root, @table, ~D[2026-12-02])
  end
end
