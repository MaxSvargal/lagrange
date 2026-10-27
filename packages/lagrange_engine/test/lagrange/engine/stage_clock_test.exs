defmodule Lagrange.Engine.StageClockTest do
  @moduledoc """
  The decision the dispatcher makes between slices.

  ## ⚠️ Why the property is over a pure clock rather than over a running stage

  The invariant is *for all output schedules whose longest gap is under the
  silence deadline and whose total is under the ceiling, the stage is never
  stopped by the dispatcher*. Driving that through
  `Lagrange.Engine.Workers.StageWorker` would mean sleeping a schedule in real time --
  a hundred generated schedules of minutes each -- and would grade the BEAM's
  timer resolution rather than the decision. `Lagrange.Engine.StageClock` takes
  `now` as an argument for exactly this reason, so a schedule is replayed
  instantly and exactly.

  What the worker owns and this file does not is the wiring: that the clock is
  started from the two `Bounds` functions, and that the stamp comes from
  `Lagrange.Engine.Runtime.last_output_at/1`. `Axonn.Engine.StageDispatchTest`
  grades that end.

  ## ⚠️ The invariant is the one the old code violated BY CONSTRUCTION

  The deleted `stage_dispatch_bound_ms/0` was the silence deadline plus a fixed
  margin, spent as one wall-clock `Task.yield/2`. Every schedule below whose
  total exceeds that sum would have been stopped by it, however busy it was --
  which is what happened to a coder stage streaming continuously for eleven
  minutes. So a generator that produced only short schedules would pass against
  the old code too, and grade nothing: the totals here deliberately run past
  the deadline while every gap stays under it.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Lagrange.Engine.StageClock

  @deadline 10_000
  @ceiling 200_000

  describe "🔒 a busy stage is never stopped (agents/FR-090)" do
    @tag subject: "Lagrange.Engine.StageClock#within_bounds"
    property "🔒 no schedule under both bounds is ever stopped" do
      check all(schedule <- busy_schedule()) do
        assert replay(schedule) == :ran,
               """
               A stage that produced output every #{Enum.max(schedule)}ms at
               worst, for #{Enum.sum(schedule)}ms in total, was stopped by the
               dispatcher. Both bounds were clear: the silence deadline is
               #{@deadline}ms and the ceiling is #{@ceiling}ms.

               Schedule: #{inspect(schedule)}
               """
      end
    end

    # And the fault direction.
    @tag subject: "Lagrange.Engine.StageClock#silence"
    property "🔒 a gap past the silence deadline stops it as silence" do
      check all(
              before <- busy_schedule(@ceiling - @deadline * 4),
              gap <- integer((@deadline + 1)..(@deadline * 3))
            ) do
        # ⚠️ The prefix is held well clear of the ceiling on purpose. A busy
        # schedule that has nearly spent its allowance reaches the ceiling
        # inside the added gap, which is a true answer to a different question
        # and would make this property grade the ordering instead of silence.
        assert replay(before ++ [gap]) == {:stopped, :silence, @deadline}
      end
    end

    @tag subject: "Lagrange.Engine.StageClock#ceiling"
    test "🔒 a schedule busy past the ceiling stops as the ceiling, not as silence" do
      # Every gap is a tenth of the deadline, so nothing here is ever quiet.
      schedule = List.duplicate(div(@deadline, 10), div(@ceiling, div(@deadline, 10)) + 5)

      assert replay(schedule) == {:stopped, :ceiling, @ceiling}
    end

    # ⚠️ The ordering `StageClock`'s moduledoc argues for, asserted rather than
    # left to the comment. A stage that goes quiet exactly as its ceiling
    # arrives is silent, and telling its operator to raise a number would send
    # them to change a setting for a model that stopped answering.
    @tag subject: "Lagrange.Engine.StageClock#both_expire"
    test "🔒 when both expire in one slice, the answer is silence" do
      clock = StageClock.start(@deadline, @deadline, 0)

      assert StageClock.judge(clock, @deadline, :none) == {:stop, :silence, @deadline}
    end

    @tag subject: "Lagrange.Engine.StageClock#no_evidence"
    test "🔒 no evidence leaves the silence clock where it was, in both directions" do
      clock = StageClock.start(@deadline, @ceiling, 0)

      # Not a stamp: a `:none` that reset the clock would make a dead
      # invocation look busy forever.
      assert StageClock.judge(clock, @deadline, :none) == {:stop, :silence, @deadline}

      # And not an expiry either: a stage between its two model calls is
      # registered by nobody and must not be killed for it.
      assert {:run, _} = StageClock.judge(clock, @deadline - 1, :none)
    end

    @tag subject: "Lagrange.Engine.StageClock#backwards"
    test "🔒 a stamp that goes backwards does not hand the stage time it spent" do
      clock = StageClock.start(@deadline, @ceiling, 0)
      {:run, clock} = StageClock.judge(clock, 5_000, {:ok, 5_000})

      # An older reading than one already seen -- a lookup racing an
      # unregister. The clock must not move back to 100.
      assert StageClock.judge(clock, 5_000 + @deadline, {:ok, 100}) ==
               {:stop, :silence, @deadline}
    end
  end

  describe "the slice never overshoots a bound" do
    @tag subject: "Lagrange.Engine.StageClock#slice"
    test "it is capped by whichever bound is closer" do
      clock = StageClock.start(@deadline, @ceiling, 0)

      # Far from both: the plain slice.
      assert StageClock.slice_ms(clock, 0) == 1_000

      # 300ms of the silence deadline left, so the wait is 300ms and the stop
      # is noticed when it happens rather than up to a slice later.
      assert StageClock.slice_ms(clock, @deadline - 300) == 300

      # ⚠️ Never zero or negative: `Task.yield/2` requires a positive timeout,
      # and a loop spinning on a zero-length wait is a busy loop on a bound
      # that has already expired.
      assert StageClock.slice_ms(clock, @deadline) > 0
      assert StageClock.slice_ms(clock, @ceiling * 2) > 0
    end
  end

  # Gaps between consecutive pieces of output, in milliseconds. Every gap is
  # under the silence deadline and the total is under the ceiling, which is the
  # antecedent of the invariant -- generated rather than tabulated because the
  # claim is over all such schedules and a table is over the ones someone
  # thought of.
  defp busy_schedule(budget \\ @ceiling) do
    gen all(gaps <- list_of(integer(1..(@deadline - 1)), min_length: 1, max_length: 60)) do
      gaps
      |> Enum.reduce_while({[], 0}, fn gap, {kept, total} ->
        if total + gap < budget,
          do: {:cont, {[gap | kept], total + gap}},
          else: {:halt, {kept, total}}
      end)
      |> then(fn {kept, _total} -> Enum.reverse(kept) end)
      |> case do
        [] -> [1]
        kept -> kept
      end
    end
  end

  # Replays a schedule against the clock the way the worker's loop does: the
  # stage produces output, then the dispatcher wakes and judges. `:ran` means
  # every piece of output arrived with the stage still alive.
  defp replay(gaps) do
    clock = StageClock.start(@deadline, @ceiling, 0)

    Enum.reduce_while(gaps, {clock, 0, 0}, fn gap, {clock, now, last_output} ->
      # The dispatcher wakes at least once per slice inside the gap, and each
      # wake is a chance to stop the stage -- so the gap is walked rather than
      # jumped, which is the difference between grading the decision and
      # grading its endpoints.
      walk(clock, now, now + gap, last_output)
    end)
    |> case do
      {:stopped, _, _} = stop -> stop
      {_clock, _now, _last} -> :ran
    end
  end

  defp walk(clock, now, until, last_output) do
    slice = StageClock.slice_ms(clock, now)
    at = min(now + slice, until)

    case StageClock.judge(clock, at, stamp(last_output)) do
      {:stop, expired, bound} ->
        {:halt, {:stopped, expired, bound}}

      {:run, clock} when at >= until ->
        # The output lands at the end of the gap, and its stamp is what the
        # next gap's walk reads.
        {:cont, {clock, until, until}}

      {:run, clock} ->
        walk(clock, at, until, last_output)
    end
  end

  defp stamp(0), do: :none
  defp stamp(at), do: {:ok, at}
end
