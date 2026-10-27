defmodule Lagrange.Engine.StageClock do
  @moduledoc """
  The two bounds a dispatched stage is held to, and the decision between them.

  No processes, timers or clock of its own: every function takes `now` on
  `Lagrange.Engine.Clock.monotonic_time(:millisecond)`, so the decision is testable.
  `Lagrange.Engine.Workers.StageWorker` supplies the real clock.

  ## Two questions, two timers

  - **Has the invocation gone quiet?** `Lagrange.Engine.Models.silence_ms/0`,
    measured from the last evidence of output and RESET by each new one.
  - **Has the stage been alive too long?** `Lagrange.Engine.Models.bounds/1`,
    measured from dispatch and never reset.

  One wall-clock `Task.yield/2` for both would kill a stage that streams
  continuously and record it as having overrun a deadline.

  ## ⚠️ Silence is judged before the ceiling

  When both are reached in one slice, the honest fact is the silence: the
  ceiling did not interrupt work. `:ceiling` there would tell an operator to
  raise a setting when a model stopped answering.

  ## ⚠️ No evidence is not evidence of silence

  `:none` from the registry happens between a stage's two model calls. It is
  read as "no NEW evidence" and leaves the silence clock alone: resetting would
  make a dead invocation look busy forever, and expiring would kill every stage
  between its plan and its execute.
  """
  @moduledoc tier: :internal

  @typedoc "What the dispatcher is holding the stage to, plus where its clocks stand."
  @type t :: %{
          started_at: integer(),
          last_progress_at: integer(),
          deadline_ms: pos_integer() | :none,
          ceiling_ms: pos_integer()
        }

  # A slice is short enough that a stopped stage is noticed promptly and long
  # enough that waiting costs nothing measurable: one wakeup per second against
  # bounds of minutes and hours.
  @slice_ms 1_000

  # ⚠️ `Task.yield/2` needs a positive timeout, and a slice from a nearly expired
  # bound can round to zero or below. The floor stops a spin; it delays a stop by
  # at most this much.
  @min_slice_ms 25

  @doc "A clock for a stage dispatched at `now` under these two bounds."
  @spec start(pos_integer() | :none, pos_integer(), integer()) :: t()
  def start(deadline_ms, ceiling_ms, now)
      when ((is_integer(deadline_ms) and deadline_ms > 0) or deadline_ms == :none) and
             is_integer(ceiling_ms) and ceiling_ms > 0 do
    %{
      started_at: now,
      last_progress_at: now,
      deadline_ms: deadline_ms,
      ceiling_ms: ceiling_ms
    }
  end

  @doc """
  How long to wait before asking again.

  Never longer than what is left of either bound, so a stop is not overshot by
  a whole slice, and never longer than `#{@slice_ms}` ms.
  """
  @spec slice_ms(t(), integer()) :: pos_integer()
  def slice_ms(state, now) do
    [
      @slice_ms,
      state.ceiling_ms - (now - state.started_at)
      | silence_left(state, now)
    ]
    |> Enum.min()
    |> max(@min_slice_ms)
  end

  @doc """
  Whether the stage may keep running, given the last evidence it was alive.

  `last_output_at` is `Lagrange.Engine.Runtime.last_output_at/1`'s answer. Stops
  carry the expired bound in milliseconds.
  """
  @spec judge(t(), integer(), {:ok, integer()} | :none) ::
          {:run, t()} | {:stop, :silence | :ceiling, pos_integer()}
  def judge(state, now, last_output_at) do
    state = %{state | last_progress_at: progress_at(state, last_output_at)}

    cond do
      silent?(state, now) -> {:stop, :silence, state.deadline_ms}
      now - state.started_at >= state.ceiling_ms -> {:stop, :ceiling, state.ceiling_ms}
      true -> {:run, state}
    end
  end

  defp silence_left(%{deadline_ms: :none}, _now), do: []
  defp silence_left(state, now), do: [state.deadline_ms - (now - state.last_progress_at)]

  defp silent?(%{deadline_ms: :none}, _now), do: false
  defp silent?(state, now), do: now - state.last_progress_at >= state.deadline_ms

  # ⚠️ `max/2`: the stamp is written by another process, and an older reading
  # must not move the clock backwards.
  defp progress_at(state, {:ok, at}), do: max(state.last_progress_at, at)
  defp progress_at(state, :none), do: state.last_progress_at
end
