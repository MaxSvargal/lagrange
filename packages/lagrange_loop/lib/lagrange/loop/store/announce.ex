defmodule Lagrange.Loop.Store.Announce do
  @moduledoc """
  The change on a task run's `park`, `resume` and `fault` actions that
  announces its ask (`coding-loop/FR-362`): a park records a `parked` event
  (`coding-loop/FR-736`) and appends the `ask` row,
  and a waiting run that resumes on an answer or ends withdrawn appends
  its `closed` row, through `Lagrange.Loop.AskStream`; the park also folds
  the ask into its inbox item and the close settles it (`coding-loop/FR-363`), but a `harness`
  park reaches the inbox only once its retries are spent (`coding-loop/FR-10472`). Every way a run
  parks goes through the action, so none is missed.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Loop.{AskStream, Inbox}
  alias Lagrange.Loop.Store.Event

  @impl true
  def change(changeset, opts, _context) do
    was = changeset.data.state

    Ash.Changeset.after_action(changeset, fn _changeset, run ->
      announce(opts[:on], was, run)
      {:ok, run}
    end)
  end

  defp announce(:park, _was, run) do
    parked(run)
    AskStream.asked(run)
    if run.kind != "harness", do: Inbox.raised(run)
  end

  defp announce(:resume, :waiting, run), do: closed(run, "answered")
  defp announce(:fault, :waiting, run), do: closed(run, how(run.ask))
  defp announce(_on, _was, _run), do: :ok

  # `coding-loop/FR-736`: when the run asked, so a decision older than its ask is read as stale.
  defp parked(run) do
    Ash.create!(
      Event,
      %{
        loop_id: run.loop_id,
        task_run_id: run.id,
        repo_root: run.repo_root,
        change: run.change,
        task: run.task,
        kind: "parked",
        data: %{"kind" => run.kind}
      },
      action: :record
    )
  end

  defp closed(run, how) do
    AskStream.closed(run, how)
    Inbox.settled(run)
  end

  defp how("withdrawn: " <> _), do: "withdrawn"
  defp how(_ask), do: "ended"
end
