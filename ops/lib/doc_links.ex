defmodule Ops.DocLinks do
  @moduledoc """
  The agent-read docs of this repository, for `Gatehouse.DocLinks`
  (`verification/FR-1081`): `docs: [links:]` of `.gatehouse.exs` when it
  sets one, else the same globs from here, so the `doc_links` step reads
  them before a person adds the key.
  """

  @behaviour Gatehouse.Check

  @globs [
    "CLAUDE.md",
    "AGENTS.md",
    "docs/agents/**/*.md",
    "docs/measurements/**/*.md",
    "packages/*/usage-rules.md",
    "packages/*/priv/claude_plugin/skills/**/*.md"
  ]

  @doc "The globs of the docs the `doc_links` step reads when `.gatehouse.exs` sets none."
  def globs, do: @globs

  @impl true
  def findings(root), do: Gatehouse.DocLinks.findings(root, globs: @globs)
end
