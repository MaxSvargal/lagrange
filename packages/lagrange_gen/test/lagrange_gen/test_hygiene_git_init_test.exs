defmodule LagrangeGen.TestHygieneGitInitTest do
  use ExUnit.Case, async: true

  @tag scenario: "testing/FR-1442/S1"
  test "a git init without a branch is a hit naming its line and the replacement" do
    source = ~S'''
    {_, 0} = System.cmd("git", ["init", "-q"], cd: dir)
    git!(dir, ~w(init -q --bare))
    script = """
    git init -q
    """
    '''

    assert [
             %{line: 1, rule: :git_init_branch, instead: instead},
             %{line: 2, rule: :git_init_branch},
             %{line: 4, rule: :git_init_branch}
           ] = LagrangeGen.TestHygiene.findings(source, [:git_init_branch])

    assert instead =~ "git init -b main"
  end

  @tag scenario: "testing/FR-1442/S2"
  test "a git init that names its branch, and a list of other words, pass" do
    source = """
    git!(dir, ["init", "-q", "-b", "main"])
    git!(dir, ~w(init --initial-branch=main))
    subtypes = ["init", "api_retry", "result"]
    """

    assert LagrangeGen.TestHygiene.findings(source, [:git_init_branch]) == []
  end
end
