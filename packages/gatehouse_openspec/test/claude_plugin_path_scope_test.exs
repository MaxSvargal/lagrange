defmodule Gatehouse.OpenSpec.ClaudePluginPathScopeTest do
  @moduledoc """
  The plugin's `path-in-repo.sh` binds a path list to the checkouts of its
  own repository, and `contract-guard.sh` asks it first
  (`verification/FR-1141`).
  """
  use ExUnit.Case, async: true

  # protects: verification/FR-1141

  @scripts Path.expand("../priv/claude_plugin/scripts", __DIR__)

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    product = repo!(Path.join(dir, "P"), ["openspec/changes/c/contract.yaml"])

    foreign =
      repo!(Path.join(dir, "L"), [
        "openspec/specs/bytes.ceiling",
        ".githooks/commit-msg",
        "openspec/changes/c/contract.yaml"
      ])

    {:ok, product: product, foreign: foreign}
  end

  defp repo!(root, files) do
    for file <- [".gatehouse.exs" | files] do
      path = Path.join(root, file)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, "[]\n")
    end

    git!(root, ["init", "-q", "-b", "main"])
    git!(root, ["add", "-A"])
    git!(root, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "base"])
    root
  end

  defp git!(dir, args), do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)

  defp in_repo(ctx, path) do
    {out, status} =
      System.cmd(
        Path.join(@scripts, "path-in-repo.sh"),
        [Path.join(ctx.product, ".gatehouse.exs"), path],
        cd: ctx.tmp_dir,
        stderr_to_stdout: true
      )

    assert out == ""
    status
  end

  defp guard(ctx, path) do
    input = Path.join(ctx.tmp_dir, "input.json")
    File.write!(input, JSON.encode!(%{tool_name: "Write", tool_input: %{file_path: path}}))

    {_, status} =
      System.shell(~s("#{@scripts}/contract-guard.sh" < "#{input}"),
        env: [{"CLAUDE_PROJECT_DIR", ctx.product}],
        stderr_to_stdout: true
      )

    status
  end

  @tag scenario: "verification/FR-1141/S1"
  test "a foreign repository's path is not matched", ctx do
    for path <- ["openspec/specs/bytes.ceiling", ".githooks/commit-msg", "openspec/specs/new.md"],
        do: assert(in_repo(ctx, Path.join(ctx.foreign, path)) == 1, path)
  end

  @tag scenario: "verification/FR-1141/S2"
  test "the product's own denials hold", ctx do
    worktree = Path.join(ctx.product, ".claude/worktrees/w")
    git!(ctx.product, ["worktree", "add", "-q", worktree])

    for path <- [
          Path.join(ctx.product, "openspec/specs/x.md"),
          Path.join(worktree, "openspec/specs/x.md"),
          Path.join(ctx.product, "new/dir/x.md"),
          "P/openspec/specs/x.md"
        ],
        do: assert(in_repo(ctx, path) == 0, path)

    for root <- [ctx.product, worktree],
        do: assert(guard(ctx, Path.join(root, "openspec/changes/c/contract.yaml")) == 2, root)
  end

  @tag scenario: "verification/FR-1141/S3"
  test "a foreign contract is not guarded", ctx do
    assert guard(ctx, Path.join(ctx.foreign, "openspec/changes/c/contract.yaml")) == 0
  end

  test "a project in no repository keeps its guard", ctx do
    File.rm_rf!(Path.join(ctx.product, ".git"))
    ceiling = [{"GIT_CEILING_DIRECTORIES", Path.dirname(ctx.product)}]
    list = Path.join(ctx.product, ".gatehouse.exs")

    assert {"", 2} =
             System.cmd(Path.join(@scripts, "path-in-repo.sh"), [list, list], env: ceiling)
  end

  @tag scenario: "verification/FR-1141/S4"
  test "a path cannot hide its repository", ctx do
    link = Path.join(ctx.product, "link")
    File.ln_s!("../L/openspec", link)

    assert in_repo(ctx, Path.join(link, "specs/x.md")) == 1
    assert in_repo(ctx, ctx.product <> "/openspec/../../L/openspec/specs/x.md") == 1

    file = Path.join(ctx.product, "openspec/changes/c/linked.yaml")
    File.ln_s!("../../../../L/openspec/changes/c/contract.yaml", file)
    assert in_repo(ctx, file) == 1

    File.ln_s!(Path.join(ctx.product, "openspec"), Path.join(ctx.foreign, "back"))
    contract = "changes/c/contract.yaml"
    assert in_repo(ctx, Path.join([ctx.foreign, "back", contract])) == 0
    assert guard(ctx, Path.join([ctx.foreign, "back", contract])) == 2
    assert guard(ctx, link <> "/../openspec/" <> contract) == 2
  end
end
