defmodule Ops.ChangelogMergeTest do
  @moduledoc """
  `testing/FR-942/S1` -- two new entries merge without a conflict.
  `testing/FR-942/S2` -- a breaking entry survives a merge.
  """
  use ExUnit.Case, async: true

  alias Gatehouse.PackageSurface.Api

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @root Path.expand("../..", __DIR__)
  @package "packages/lagrange_demo"
  @template "packages/lagrange_kernel/priv/templates/extension"
  @base "# Changelog\n\n## Unreleased\n\n- Base entry.\n"

  defp git(repo, args) do
    identity = ["-c", "user.name=Scratch", "-c", "user.email=scratch@example.com"]
    System.cmd("git", identity ++ args, cd: repo, stderr_to_stdout: true)
  end

  defp git!(repo, args), do: {_, 0} = git(repo, args)

  defp write(repo, rel, body) do
    path = Path.join(repo, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp commit!(repo, message) do
    git!(repo, ["add", "-A"])
    git!(repo, ["commit", "-q", "-m", message])
  end

  defp scratch!(repo, changelog, attributes) do
    git!(repo, ["init", "-q", "-b", "main"])
    write(repo, ".gitattributes", attributes)
    write(repo, changelog, @base)
    commit!(repo, "base")
  end

  defp branch!(repo, name, changelog, addition) do
    git!(repo, ["checkout", "-q", "-b", name, "main"])
    File.write!(Path.join(repo, changelog), addition, [:append])
    commit!(repo, name)
  end

  defp merge_second(repo, changelog, first, second) do
    branch!(repo, "first", changelog, first)
    branch!(repo, "second", changelog, second)
    git!(repo, ["checkout", "-q", "first"])
    git(repo, ["merge", "--no-edit", "second"])
  end

  defp repository_attributes, do: File.read!(Path.join(@root, ".gitattributes"))

  for changelog <- [@package <> "/CHANGELOG.md", @template <> "/CHANGELOG.md"] do
    @changelog changelog

    @tag scenario: "testing/FR-942/S1"
    test "testing/FR-942/S1 two new entries merge in #{changelog}", %{tmp_dir: repo} do
      scratch!(repo, @changelog, repository_attributes())

      assert {_, 0} = merge_second(repo, @changelog, "- From first.\n", "- From second.\n")

      merged = File.read!(Path.join(repo, @changelog))
      assert merged =~ "- From first.\n"
      assert merged =~ "- From second.\n"
      refute merged =~ "<<<<<<<"
    end
  end

  test "the same merge without the changelog lines conflicts", %{tmp_dir: repo} do
    changelog = @package <> "/CHANGELOG.md"
    scratch!(repo, changelog, "")

    assert {_, 1} = merge_second(repo, changelog, "- From first.\n", "- From second.\n")
  end

  @tag scenario: "testing/FR-942/S2"
  test "testing/FR-942/S2 a breaking entry survives a merge", %{tmp_dir: repo} do
    changelog = @package <> "/CHANGELOG.md"
    package = Path.join(repo, @package)
    scratch!(repo, changelog, repository_attributes())

    write(repo, @package <> "/lib/runner.ex", runner("  def run(a), do: a\n  def stop, do: :ok"))
    write(repo, @package <> "/api.snapshot", Api.render(package))
    previous = Api.rows(package)
    write(repo, @package <> "/lib/runner.ex", runner("  def stop, do: :ok"))
    write(repo, @package <> "/api.snapshot", Api.render(package))
    commit!(repo, "drop run/1")

    breaking = "\n### Breaking\n\n- `Demo.Runner.run/1` is gone; call `stop/0`.\n"

    assert {_, 0} = merge_second(repo, changelog, breaking, "- An ordinary entry.\n")

    assert File.read!(Path.join(repo, changelog)) =~ "An ordinary entry."
    assert Api.problems(package, previous) == []
  end

  defp runner(funs) do
    """
    defmodule Demo.Runner do
      @moduledoc "Runs."
    #{funs}
    end
    """
  end
end
