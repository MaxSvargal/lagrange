defmodule Gatehouse.SourceRules.ClaimFetch do
  @moduledoc """
  Code, skills and agent docs never fetch a claim into a local ref
  (`coding-loop/FR-939`): a refspec whose source is `refs/claims/` or
  `refs/ids/` and whose destination is a ref is named with its line.
  `git fetch REMOTE SHA`, `ls-remote` and `cat-file` stay allowed.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @globs [
    "packages/lagrange_loop/lib/**/*.ex",
    "packages/gatehouse_openspec/lib/**/*.ex",
    "packages/gatehouse_openspec/priv/claude_plugin/skills/**/*.md",
    "docs/agents/**/*.md"
  ]

  @refspec ~r{\+?refs/(?:claims|ids)/[^\s:'"`]*:refs/[^\s'"`]*}

  @impl true
  def rules, do: [rule("claim_fetch", &check/1)]

  defp check(root) do
    for rel <- files(root, @globs),
        line <- lines(root, rel, {"claim_fetch", "refspec"}, re(@refspec)),
        do: %{file: rel, line: line, message: message(root, rel, line)}
  end

  defp message(root, rel, line) do
    spec =
      root
      |> Path.join(rel)
      |> File.read!()
      |> String.split("\n")
      |> Enum.at(line - 1, "")
      |> then(&Regex.run(@refspec, &1))
      |> List.wrap()
      |> List.first("refs/claims/...:refs/...")

    "fetches a claim into a local ref (#{spec}); read it with " <>
      "`git ls-remote REMOTE refs/claims/C` and `git cat-file -p SHA`, " <>
      "fetching a missing blob with `git fetch REMOTE SHA`"
  end
end
