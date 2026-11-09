defmodule Mix.Tasks.Gatehouse.DocsReads do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Counts how often sessions read each agent doc and spec, and each of its sections"
  @moduledoc """
  Prints how often Claude Code sessions of this repository read its agent
  docs, per file and per section (`verification/FR-1076`), from the
  transcripts under `$CLAUDE_CONFIG_DIR/projects` (default
  `~/.claude/projects`) and each `--projects` directory. Writes nothing.

      mix gatehouse.docs_reads
      mix gatehouse.docs_reads --since 2026-10-16 --projects ~/.claude-work/projects
  """
  use Mix.Task

  alias Gatehouse.{Config, DocsReads}

  @impl Mix.Task
  def run(argv) do
    {opts, _rest} =
      OptionParser.parse!(argv, strict: [since: :string, top: :integer, projects: :keep])

    checkout = Config.root()
    projects = DocsReads.projects(System.get_env("CLAUDE_CONFIG_DIR"), extra(opts))

    Mix.shell().info(
      DocsReads.report(repo(checkout), checkout, projects, opts[:since], opts[:top] || 5)
    )
  end

  defp extra(opts), do: opts |> Keyword.get_values(:projects) |> Enum.map(&Path.expand/1)

  # The main checkout of the repository, so a linked worktree's sessions and
  # the main checkout's count together.
  defp repo(checkout) do
    case System.cmd("git", ["rev-parse", "--path-format=absolute", "--git-common-dir"],
           cd: checkout,
           stderr_to_stdout: true
         ) do
      {common, 0} -> common |> String.trim() |> Path.dirname()
      _not_git -> checkout
    end
  end
end
