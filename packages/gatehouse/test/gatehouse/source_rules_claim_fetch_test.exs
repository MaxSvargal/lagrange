defmodule Gatehouse.SourceRulesClaimFetchTest do
  # protects: coding-loop/FR-939 a claim fetched into a local ref, whose blob
  # breaks every gc of the clone.
  use ExUnit.Case, async: true

  alias Gatehouse.SourceRules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp findings(dir),
    do: SourceRules.findings([SourceRules.ClaimFetch], dir, "claim_fetch", config_root: dir)

  @tag scenario: "coding-loop/FR-939/S1"
  test "code that fetches claims into a ref is named with its line and refspec", %{
    tmp_dir: dir
  } do
    put(
      dir,
      "packages/lagrange_loop/lib/lagrange/loop/claims.ex",
      """
      defmodule Lagrange.Loop.Claims do
        def sync(root),
          do: System.cmd("git", ["fetch", "origin", "+refs/claims/*:refs/remotes/claims/*"], cd: root)
      end
      """
    )

    put(
      dir,
      "packages/gatehouse_openspec/lib/gatehouse/open_spec/id_claims.ex",
      """
      defmodule Gatehouse.OpenSpec.IdClaims do
        def one(root, id),
          do: System.cmd("git", ["fetch", "origin", "refs/ids/\#{id}:refs/ids/\#{id}"], cd: root)
      end
      """
    )

    assert [ids, claims] = dir |> findings() |> Enum.sort_by(& &1.file)

    assert %{file: "packages/gatehouse_openspec/lib/gatehouse/open_spec/id_claims.ex", line: 3} =
             ids

    assert ids.message =~ "refs/ids/"

    assert %{file: "packages/lagrange_loop/lib/lagrange/loop/claims.ex", line: 3} = claims
    assert claims.message =~ "+refs/claims/*:refs/remotes/claims/*"
    assert claims.message =~ "git fetch REMOTE SHA"
  end

  @tag scenario: "coding-loop/FR-939/S1"
  test "fetching a claim's blob by sha, ls-remote and cat-file pass", %{tmp_dir: dir} do
    put(
      dir,
      "packages/lagrange_loop/lib/lagrange/loop/claims.ex",
      """
      defmodule Lagrange.Loop.Claims do
        def read(root, c) do
          System.cmd("git", ["ls-remote", "origin", "refs/claims/\#{c}"], cd: root)
          System.cmd("git", ["fetch", "origin", "abc123"], cd: root)
          System.cmd("git", ["cat-file", "-p", "abc123"], cd: root)
        end
      end
      """
    )

    assert findings(dir) == []
  end

  @tag scenario: "coding-loop/FR-939/S3"
  test "a skill that advises the fetch is named with its line", %{tmp_dir: dir} do
    put(
      dir,
      "packages/gatehouse_openspec/priv/claude_plugin/skills/lane/SKILL.md",
      """
      # Lane

      To see who holds a change, run
      `git fetch origin refs/claims/*:refs/remotes/claims/*` first.
      """
    )

    put(
      dir,
      "docs/agents/claims.md",
      "Read a claim with `git ls-remote origin refs/claims/C` and `git cat-file -p SHA`.\n"
    )

    assert [skill] = findings(dir)

    assert %{
             file: "packages/gatehouse_openspec/priv/claude_plugin/skills/lane/SKILL.md",
             line: 4
           } = skill
  end
end
