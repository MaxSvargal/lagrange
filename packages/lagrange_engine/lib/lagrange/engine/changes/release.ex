defmodule Lagrange.Engine.Changes.Release do
  @moduledoc """
  The posture four changes on `Lagrange.Engine.Run` and
  `Lagrange.Engine.Gate` share: **let go of what the row was holding, log
  what would not let go, and never fail the transition**.

  Used by `ReapInvocation`, `ReleaseHeldResources`, `ExpireRunWithGate` and
  `ReleaseTenantSlot`. A run unable to record that it ended, because a process
  would not die, a counter row was locked or a sandbox was unreachable, is worse
  than the thing it failed to release.

  ⚠️ Only the plumbing lives here. Why each resource is safe to release late stays
  in each module's own moduledoc.

  ## `after_commit` and `after_write` are not interchangeable

  `after_commit/3` is `Ash.Changeset.after_transaction/2`, for anything
  **irreversible**: a rollback does not revive a killed process or a destroyed
  sandbox. The window between commit and release is why a reaping is never the
  guarantee; the refusals downstream are.

  `after_write/3` is `Ash.Changeset.after_action/2`, inside the transaction, for a
  release a rollback must take back (a counter decrement).

  ## Every step answers the caller's result, not its own

  A step answers `:ok` (the result stands), `{:ok, record}` (that record becomes the
  result) or `{:error, reason}` (logged through `describe`; the result stands).

  ⚠️ A step that **raises or exits** counts as `{:error, exception}`: otherwise a raise
  reports a committed ending as failed, or rolls a real ending back over a counter.
  """
  @moduledoc tier: :internal

  require Logger

  @type step :: (term() -> :ok | {:ok, term()} | {:error, term()})

  @doc """
  Runs `step` on the committed record, after the transaction.

  `describe` builds the clause the warning opens with -- "run <id> did not
  fully release" -- so an operator reads what failed to happen before reading
  why. It is called only on the failing path.

  Nothing runs when the transition itself did not happen: there is no record to
  release anything for, which is the case the split exists for.
  """
  @spec after_commit(Ash.Changeset.t(), step(), describe: (term() -> String.t())) ::
          Ash.Changeset.t()
  def after_commit(changeset, step, describe: describe)
      when is_function(step, 1) and is_function(describe, 1) do
    Ash.Changeset.after_transaction(changeset, fn _changeset, result ->
      settle(result, step, describe)
    end)
  end

  @doc """
  Runs `step` on the written record, inside the transaction.

  For a release a rollback must take back with it. See the moduledoc on why
  that is the narrower of the two and not the default.
  """
  @spec after_write(Ash.Changeset.t(), step(), describe: (term() -> String.t())) ::
          Ash.Changeset.t()
  def after_write(changeset, step, describe: describe)
      when is_function(step, 1) and is_function(describe, 1) do
    Ash.Changeset.after_action(changeset, fn _changeset, record ->
      settle({:ok, record}, step, describe)
    end)
  end

  defp settle({:ok, record} = result, step, describe) do
    case run(step, record) do
      :ok ->
        result

      {:ok, replacement} ->
        {:ok, replacement}

      {:error, reason} ->
        Logger.warning("agents: #{describe.(record)}: #{inspect(reason)}")
        result
    end
  end

  # The transition did not happen. Nothing has ended, parked or expired, so
  # nothing is released.
  defp settle(result, _step, _describe), do: result

  # ⚠️ A raise is a failure to release exactly as an `{:error, _}` is: past the
  # commit it would reach the caller as an exception on a finished transition, and
  # inside `after_action` it would roll the ending back. A retry cannot fix either.
  defp run(step, record) do
    step.(record)
  rescue
    exception -> {:error, exception}
  catch
    :exit, reason -> {:error, {:exit, reason}}
  end
end
