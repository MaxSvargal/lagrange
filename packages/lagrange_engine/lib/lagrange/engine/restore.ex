defmodule Lagrange.Engine.Restore do
  @moduledoc """
  A run's side of giving a failed run's preview back (`agents/FR-335`):
  records its start at its first coder stage, hands the restore to the
  attachment through `Lagrange.Engine.Workspace.restore_holder/2` with the
  pipeline's migration rollback, records the outcome, and tells a later
  coder about the attempt kept.
  """
  @moduledoc tier: :public

  require Ash.Query
  require Logger

  alias Lagrange.Engine
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.RunWorkspace
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Workspace

  @doc "Records the run's start once; a run with no workspace records nothing."
  @spec record_start(Run.t()) :: {:ok, Run.t()}
  def record_start(%Run{} = run) do
    with {:ok, %Run{} = run} <- Ash.get(Run, run.id, authorize?: false),
         nil <- RunWorkspace.start_commit_sha(run),
         {:ok, root} when is_binary(root) <- workspace(run),
         _captured <- Workspace.checkpoint(root, Workspace.platform_author()),
         {:ok, head} <- Workspace.head(root),
         {:ok, run} <-
           Engine.record_run_attachment(
             run,
             :start,
             %{start_commit_sha: head, migrations_before: applied(run)},
             authorize?: false
           ) do
      {:ok, run}
    else
      start when is_binary(start) ->
        {:ok, run}

      other ->
        Logger.warning("run #{run.id}: start not recorded: #{inspect(other)}")
        {:ok, run}
    end
  end

  @doc """
  Restores the failed run `run_id` through its hosting attachment, records
  the outcome on the run and as a `:run_restored` event, and answers it.
  `unwind:` replaces the migration rollback, `(run, versions) -> :ok |
  {:error, reason}`; `restart:` replaces the preview restart, `(run) -> :ok |
  {:error, reason}`.
  """
  @spec run(String.t(), keyword()) :: map() | nil
  def run(run_id, opts \\ []) do
    with {:ok, %Run{} = run} <- Ash.get(Run, run_id, authorize?: false),
         %{} = outcome <- Workspace.restore_holder(run.id, holder_opts(run, opts)) do
      record(run, outcome)
      outcome
    else
      _nothing_started -> nil
    end
  end

  defp holder_opts(run, opts) do
    unwind = Keyword.get(opts, :unwind, &unwind/2)
    restart = Keyword.get(opts, :restart, &restart/1)

    [
      unwind: &unwind.(run, &1),
      restart: fn _environment_id -> restart.(run) end,
      authorize?: false
    ]
  end

  defp restart(run), do: Workspace.restart_preview(RunWorkspace.environment_id(run))

  defp unwind(_run, []), do: :ok

  defp unwind(run, versions),
    do: Pipelines.call(Pipelines.restore(run), :unwind, [run, versions], :ok)

  defp applied(run), do: Pipelines.call(Pipelines.restore(run), :applied, [run], [])

  defp record(run, outcome) do
    with {:ok, _run} <- Engine.record_run_attachment(run, :restore, outcome, authorize?: false),
         {:ok, _event} <-
           Engine.emit_run_event(%{run_id: run.id, kind: :run_restored, payload: outcome},
             authorize?: false
           ) do
      :ok
    else
      error -> Logger.warning("run #{run.id}: restore not recorded: #{inspect(error)}")
    end
  end

  @doc """
  What the coder of `run` is told about the latest failed run in its project
  whose attempt was kept, unless a run completed after it; `nil` otherwise.
  """
  @spec kept_attempt(Run.t() | nil) :: String.t() | nil
  def kept_attempt(%Run{} = run) do
    with %Run{state: :failed} = failed <- last_ended(run),
         %{"ref" => ref} = restore <- RunWorkspace.restore(failed),
         {:ok, root} when is_binary(root) <- workspace(run),
         {:ok, kept} <- Workspace.git(root, ["rev-parse", "--verify", "--quiet", ref]) do
      """
      Run #{failed.id} failed (#{failed.terminal_cause}) and its attempt is kept under #{ref}. \
      #{served(restore)} Restore any of its files with `git checkout #{ref} -- <path>` when it helps.
      Files it changed:
      #{changed(root, RunWorkspace.start_commit_sha(failed), String.trim(kept))}
      Its last failures:
      #{last_failures(failed)}\
      """
    else
      _none -> nil
    end
  end

  def kept_attempt(_run), do: nil

  defp last_ended(run) do
    Run
    |> Ash.Query.filter(
      project_id == ^run.project_id and id != ^run.id and state in [:failed, :completed]
    )
    |> Ash.Query.sort(terminated_at: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read_one(authorize?: false)
    |> case do
      {:ok, ended} -> ended
      _unreadable -> nil
    end
  end

  defp served(%{"outcome" => "restored"}),
    do: "The workspace was restored to the version before it."

  defp served(%{"reason" => reason}),
    do: "The workspace was left as it ended: #{reason}."

  defp changed(root, start, kept) when is_binary(start) and is_binary(kept) do
    case Workspace.changed_since(root, start, kept) do
      {:ok, [_ | _] = entries} ->
        Enum.map_join(entries, "\n", fn {_status, path} -> "- " <> path end)

      _none ->
        "(none)"
    end
  end

  defp changed(_root, _start, _kept), do: "(none)"

  defp last_failures(failed),
    do: Pipelines.call(Pipelines.restore(), :failures, [failed], "(none recorded)")

  defp workspace(run), do: RunWorkspace.workspace(run)
end
