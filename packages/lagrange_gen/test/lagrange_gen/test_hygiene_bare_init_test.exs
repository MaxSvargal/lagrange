# guards: the git_init_bare_pathless test-hygiene row refuses a bare init that names no path (testing/FR-9161)
defmodule LagrangeGen.TestHygieneBareInitTest do
  use ExUnit.Case, async: true

  @tag scenario: "testing/FR-9161/S1"
  test "a bare init with only flags is a hit naming its line and the replacement" do
    source = ~S'''
    git!(origin, ["init", "-q", "--bare", "-b", "main"])
    git!(dir, ~w(init -q --bare -b main))
    script = """
    git init --bare -b main
    """
    {_, 0} = System.cmd("git", ["init", "--bare"], cd: dir)
    '''

    assert [
             %{line: 1, rule: :git_init_bare_pathless, instead: instead},
             %{line: 2, rule: :git_init_bare_pathless},
             %{line: 4, rule: :git_init_bare_pathless},
             %{line: 6, rule: :git_init_bare_pathless}
           ] = LagrangeGen.TestHygiene.findings(source, [:git_init_bare_pathless])

    assert instead =~ "PATH"
  end

  @tag scenario: "testing/FR-9161/S2"
  test "a bare init that names its path, and a non-bare init, pass" do
    source = ~S'''
    git!(dir, ["init", "-q", "--bare", "-b", "main", origin])
    git!(dir, ["init", "--bare", Path.join(dir, "origin.git")])
    git!(dir, ~w(init -q --bare -b main #{origin}))
    script = "git init -q --bare -b main \"$remote\""
    git init --bare -b main origin.git
    git!(dir, ["init", "-q", "-b", "main"])
    '''

    assert LagrangeGen.TestHygiene.findings(source, [:git_init_bare_pathless]) == []
  end
end
