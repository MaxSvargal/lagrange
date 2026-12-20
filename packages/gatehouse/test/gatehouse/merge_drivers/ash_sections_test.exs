defmodule Gatehouse.MergeDrivers.AshSectionsTest do
  # protects: gates/FR-2000 a landing commits the regenerated Ash sections
  use ExUnit.Case, async: true

  alias Gatehouse.{Config, GitFixture, MergeDrivers}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @contract "openspec/specs/orders/contract.md"

  setup %{tmp_dir: tmp} do
    repo = Path.join(tmp, "repo")
    File.mkdir_p!(repo)
    mix = Path.join(tmp, "mix")
    calls = Path.join(tmp, "calls")

    File.write!(mix, """
    #!/bin/sh
    echo "$@" >> #{calls}
    sed -i 's/stale/current/' #{@contract}
    """)

    File.chmod!(mix, 0o755)
    {:ok, repo: repo, mix: mix, calls: calls}
  end

  defp sections(repo, mix),
    do: Config.with_scoped(:mix, mix, fn -> MergeDrivers.ash_sections(repo) end)

  defp git(repo, args) do
    {out, 0} = System.cmd("git", args, cd: repo)
    String.trim(out)
  end

  @tag scenario: "gates/FR-2000/S1"
  test "stale generated sections land as one derived commit", %{repo: repo, mix: mix} do
    GitFixture.repo!(repo, %{
      @contract =>
        "# Declared contract\n\n<!-- ash-derived:start -->\nstale\n<!-- ash-derived:end -->\n",
      "mix.lock" => "lock\n"
    })

    git(repo, ~w(config user.email t@example.com))
    git(repo, ~w(config user.name t))
    head = git(repo, ~w(rev-parse HEAD))

    assert sections(repo, mix) == :ok
    assert git(repo, ~w(log -1 --format=%s)) == "specs: regenerate Ash sections"
    assert git(repo, ["diff", "--name-only", head, "HEAD"]) == @contract
    assert File.read!(Path.join(repo, @contract)) =~ "current"

    assert sections(repo, mix) == :ok
    assert git(repo, ~w(rev-list --count HEAD)) == "2"
  end

  test "a stale api.snapshot lands as its own derived commit", %{repo: repo, calls: calls} do
    GitFixture.repo!(repo, %{"packages/a/api.snapshot" => "stale\n", "mix.lock" => "lock\n"})
    git(repo, ~w(config user.email t@example.com))
    git(repo, ~w(config user.name t))
    head = git(repo, ~w(rev-parse HEAD))

    mix = Path.join(Path.dirname(calls), "mix_api")

    File.write!(mix, """
    #!/bin/sh
    echo "$@" >> #{calls}
    sed -i 's/stale/current/' packages/a/api.snapshot
    """)

    File.chmod!(mix, 0o755)

    assert Config.with_scoped(:mix, mix, fn -> MergeDrivers.ash_sections(repo) end) == :ok
    assert File.read!(calls) == "gatehouse.api --write\n"
    assert git(repo, ~w(log -1 --format=%s)) == "api: regenerate package snapshots"
    assert git(repo, ["diff", "--name-only", head, "HEAD"]) == "packages/a/api.snapshot"
  end

  test "a tree with no generated region runs no sync and commits nothing",
       %{repo: repo, mix: mix, calls: calls} do
    GitFixture.repo!(repo, %{"README.md" => "# readme\n"})

    assert sections(repo, mix) == :ok
    refute File.exists?(calls)
    assert git(repo, ~w(rev-list --count HEAD)) == "1"
  end
end
