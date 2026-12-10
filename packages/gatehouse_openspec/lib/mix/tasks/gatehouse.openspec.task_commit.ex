defmodule Mix.Tasks.Gatehouse.Openspec.TaskCommit do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Commits what is staged as one task, or every newly ticked task, of a change"
  @moduledoc """
  Commits what is staged as task TASK of change CHANGE, with the one
  message shape a lane and the loop's runner both write
  (`coding-loop/FR-145`), as `Gatehouse.OpenSpec.TaskCommit` builds it.
  The staged `tasks.md` must tick TASK. `--ticked` in place of TASK commits
  what is staged as every task the staged `tasks.md` ticks and HEAD's
  leaves open, each with its `Fault-injection:` and `Caught-by:` lines, as
  a lane's one commit at its end (`coding-loop/FR-521`). `--trailer` adds a
  `Test-Rewrite:` or `Co-Authored-By:` trailer and may repeat. The subject
  (`coding-loop/FR-237`) is the first sentence of `--subject TEXT`, else of
  the task's `{subject: TEXT}` marker, else the change's title and the task
  id; a product whose commit-msg hook refuses the task's language takes the
  title, or `--subject` in English. A refused commit names both ways out. The commit runs the repository's hooks, and the `test_integrity` guard runs first as an agent (`coding-loop/FR-267`). For an approved change it first takes the claim on the change for the branch checked out, and refuses, naming the holder, when another branch holds it (`coding-loop/FR-515`); a remote that does not answer defers the claim and the commit goes ahead (`coding-loop/FR-2176`).

      mix gatehouse.openspec.task_commit CHANGE TASK
      mix gatehouse.openspec.task_commit CHANGE --ticked
      mix gatehouse.openspec.task_commit CHANGE TASK --subject "Add the stock check"
      mix gatehouse.openspec.task_commit CHANGE TASK --trailer "Co-Authored-By: Model <model@example.com>"
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.TaskCommit

  @impl Mix.Task
  def run(argv) do
    {opts, args} =
      OptionParser.parse!(argv, strict: [trailer: :keep, ticked: :boolean, subject: :string])

    trailers = Keyword.get_values(opts, :trailer)

    commit =
      case {args, opts[:ticked] == true} do
        {[change, task], false} ->
          {change, &TaskCommit.commit(&1, change, task, trailers, &2)}

        {[change], true} ->
          {change, &TaskCommit.commit_ticked(&1, change, trailers, &2)}

        {[_, _], true} ->
          Mix.raise("task_commit: give TASK or --ticked, not both")

        _ ->
          Mix.raise(
            "task_commit: give CHANGE and TASK, as `task_commit add-a-thing 2.1`, or CHANGE --ticked"
          )
      end

    {change, run} = commit
    root = Gatehouse.Config.root()
    openspec = Gatehouse.OpenSpec.settings(root)[:root]

    with {:error, reason} <- Gatehouse.SourceRules.TestIntegrity.run(root, actor: :agent) do
      Mix.raise("task_commit: test_integrity: " <> reason <> "; nothing was committed")
    end

    with {:error, reason} <- Gatehouse.OpenSpec.ChangeClaim.take(root, openspec, change) do
      Mix.raise("task_commit: " <> reason <> "; nothing was committed")
    end

    case run.(root, openspec: openspec, subject: opts[:subject]) do
      {:ok, sha} ->
        Mix.shell().info("#{change}: committed #{sha}")
        Gatehouse.OpenSpec.ChangeClaim.refresh(root, change)

      {:error, reason} ->
        Mix.raise("task_commit: " <> reason <> "; nothing was committed")
    end
  end
end
