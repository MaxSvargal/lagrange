defmodule Mix.Tasks.Gatehouse.Openspec.TaskCommit do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Commits what is staged as one task of a change"
  @moduledoc """
  Commits what is staged as task TASK of change CHANGE, with the one
  message shape a lane and the loop's runner both write
  (`coding-loop/FR-145`), as `Gatehouse.OpenSpec.TaskCommit` builds it.
  The staged `tasks.md` must tick TASK. `--trailer` adds a
  `Test-Rewrite:` or `Co-Authored-By:` trailer and may repeat. The commit runs the repository's hooks, and the `test_integrity` guard runs first as an agent (`coding-loop/FR-267`).

      mix gatehouse.openspec.task_commit CHANGE TASK
      mix gatehouse.openspec.task_commit CHANGE TASK --trailer "Co-Authored-By: Model <model@example.com>"
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.TaskCommit

  @impl Mix.Task
  def run(argv) do
    {opts, args} = OptionParser.parse!(argv, strict: [trailer: :keep])
    trailers = Keyword.get_values(opts, :trailer)

    [change, task] =
      case args do
        [_, _] = both -> both
        _ -> Mix.raise("task_commit: give CHANGE and TASK, as `task_commit add-a-thing 2.1`")
      end

    root = Gatehouse.Config.root()
    openspec = Gatehouse.OpenSpec.settings(root)[:root]

    with {:error, reason} <- Gatehouse.SourceRules.TestIntegrity.run(root, actor: :agent) do
      Mix.raise("task_commit: test_integrity: " <> reason <> "; nothing was committed")
    end

    case TaskCommit.commit(root, change, task, trailers, openspec: openspec) do
      {:ok, sha} -> Mix.shell().info("#{change} #{task}: committed #{sha}")
      {:error, reason} -> Mix.raise("task_commit: " <> reason <> "; nothing was committed")
    end
  end
end
