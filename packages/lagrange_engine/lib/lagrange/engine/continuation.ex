defmodule Lagrange.Engine.Continuation do
  @moduledoc """
  Puts a question the platform took away from a person back in front of them.

  A run parked at an open gate must not be stranded however long it waits.
  When the platform ends one anyway (the `:stranded` sweep, whose teardown
  cancels the gate), the person holds an answer to a cancelled question.

  ## A successor, not a reopened run

  A run ends exactly once (a unique terminal index; no way out of `:failed`;
  the teardown already released its resources). So the old run keeps its
  record, and a **successor** in the same thread takes the question over:
  admitted, started at the asking role, given a finished copy of the asking
  stage (the anchor `Lagrange.Engine.Gates.decide/4` resumes from), and parked at a
  gate of the same kind with the same `awaited`.

  ## Which runs qualify

  Read under a row lock on the ended run, so two presses continue it once:

    * it ended with a cause in `Lagrange.Engine.TerminalCause.recoverable_causes/0`;
    * its last gate was cancelled no earlier than the run ended, i.e. by the
      teardown, so it was open when the run was stranded;
    * it is still the thread's latest run: a person who started another has
      moved on.

  Anything else is `{:error, {:not_continuable, run_id, why}}`. A caller that
  answers only one kind of question names it as `kind:`.

  ⚠️ The successor carries no work of its own: the caller moves the old run's
  output onto it (the product's recovery, in the same transaction).
  """
  @moduledoc tier: :public

  require Ash.Query

  alias Lagrange.Engine
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Gate
  alias Lagrange.Engine.Events
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.Successor
  alias Lagrange.Engine.TerminalCause
  alias Lagrange.AshOpts

  # The causes this continues are the set every reader shares.
  @recoverable TerminalCause.recoverable_causes()

  @type continued :: %{from: Run.t(), run: Run.t(), gate: Gate.t()}

  @doc """
  Continues `run_id` in a successor parked at the question the platform
  cancelled. Runs in its own transaction, or in the caller's when there is one.
  """
  @spec continue(String.t(), keyword()) :: {:ok, continued()} | {:error, term()}
  def continue(run_id, opts) when is_binary(run_id) do
    Events.transact([Run, Stage, Gate], fn -> successor(run_id, opts) end)
  end

  @doc """
  Whether `continue/2` would continue `run_id`, without writing anything.
  """
  @spec continuable?(String.t(), keyword()) :: boolean()
  def continuable?(run_id, opts) when is_binary(run_id) do
    with {:ok, run} <- fetch_run(run_id, opts, lock?: false),
         {:ok, gate} <- cut_short_gate(run, opts),
         :ok <- asked(gate, run, opts),
         :ok <- latest(run, opts) do
      true
    else
      _not -> false
    end
  end

  # The bare map on success: `Events.transact/2` wraps what its function
  # returns in `{:ok, _}` itself, and rolls back on `{:error, _}`.
  defp successor(run_id, opts) do
    with {:ok, run} <- fetch_run(run_id, opts, lock?: true),
         {:ok, gate} <- cut_short_gate(run, opts),
         :ok <- asked(gate, run, opts),
         :ok <- latest(run, opts),
         {:ok, %{run: successor, gate: reopened}} <-
           Successor.build(run, gate, run.thread_id, opts) do
      %{from: run, run: successor, gate: reopened}
    end
  end

  # ⚠️ The lock is the whole of "two presses continue it once": the second waits
  # here, then finds the first's successor is the thread's latest and is refused.
  defp fetch_run(run_id, opts, lock?: lock?) do
    Run
    |> Ash.Query.filter(id == ^run_id)
    |> then(&if lock?, do: Ash.Query.lock(&1, "FOR UPDATE"), else: &1)
    |> Ash.read_one(AshOpts.take(opts))
    |> case do
      {:ok, %Run{} = run} -> {:ok, run}
      {:ok, nil} -> {:error, {:run_not_found, run_id}}
      {:error, reason} -> {:error, {:run_not_found, run_id, reason}}
    end
  end

  defp cut_short_gate(%Run{state: :failed, terminal_cause: cause} = run, opts)
       when cause in @recoverable do
    case Engine.list_gates_for_run(run.id, AshOpts.take(opts)) do
      {:ok, []} ->
        refuse(run, :asked_nothing)

      {:ok, gates} ->
        case List.last(gates) do
          %Gate{state: :cancelled} = gate ->
            if cancelled_by_the_end?(gate, run),
              do: {:ok, gate},
              else: refuse(run, :gate_gone_first)

          %Gate{} ->
            refuse(run, :question_settled)
        end

      {:error, reason} ->
        {:error, {:gates_not_listed, run.id, reason}}
    end
  end

  defp cut_short_gate(%Run{} = run, _opts), do: refuse(run, :not_ended_by_the_platform)

  # `:kind` narrows which question the caller is able to answer. A design
  # choice pressed on a run whose last question was the page collection must
  # not reopen that question and then answer it with a variant id.
  defp asked(gate, run, opts) do
    case Keyword.get(opts, :kind) do
      nil -> :ok
      kind when kind == gate.kind -> :ok
      _other -> refuse(run, {:asked_something_else, gate.kind})
    end
  end

  # The teardown cancels the open gate after the run's own transition commits,
  # so its cancellation is stamped at or after `terminated_at`.
  defp cancelled_by_the_end?(gate, run),
    do: DateTime.compare(gate.updated_at, run.terminated_at) != :lt

  defp latest(run, opts) do
    case Engine.latest_run_for_thread(run.thread_id, AshOpts.take(opts)) do
      {:ok, %Run{id: id}} when id == run.id -> :ok
      {:ok, _later} -> refuse(run, :thread_moved_on)
      {:error, reason} -> {:error, {:thread_not_read, run.thread_id, reason}}
    end
  end

  defp refuse(run, why), do: {:error, {:not_continuable, run.id, why}}
end
