defmodule LagrangeTestKit.Within do
  @moduledoc """
  A wait for a state that emits no event, bounded by a deadline
  (`testing/FR-1099`). For a state with an event, `Events.assert_event/2`
  is the wait.
  """
  @moduledoc tier: :public

  @first_pause 10

  @doc """
  Calls `fun` until it returns a truthy value other than `{:waiting, detail}`
  and returns that value; `{:waiting, detail}` says why it is not there yet. Between
  calls it pauses 10, 20, 40 ... ms, never past the deadline, and when the
  deadline passes it fails naming `label:` and the last value `fun` returned.
  Options: `timeout:` (ms, default 1000 scaled by the host load,
  `testing/FR-1486`; a given value is kept), `label:`, and for the kit's own
  tests `clock:` (a function returning monotonic ms) and `pause:` (a function
  taking ms).
  """
  @spec until((-> term()), keyword()) :: term()
  def until(fun, opts \\ []) when is_function(fun, 0) do
    clock = Keyword.get(opts, :clock, fn -> System.monotonic_time(:millisecond) end)
    pause = Keyword.get(opts, :pause, &Process.sleep/1)

    deadline =
      clock.() + Keyword.get_lazy(opts, :timeout, fn -> LagrangeTestKit.Load.scale(1_000) end)

    label = Keyword.get(opts, :label, "the state")
    wait(fun, %{clock: clock, pause: pause, deadline: deadline, label: label}, @first_pause)
  end

  defp wait(fun, wait, step) do
    value = fun.()
    left = wait.deadline - wait.clock.()

    cond do
      value && not match?({:waiting, _}, value) ->
        value

      left <= 0 ->
        raise ExUnit.AssertionError,
          message: "#{wait.label} did not hold in time; the last value was #{inspect(value)}"

      true ->
        wait.pause.(min(step, left))
        wait(fun, wait, step * 2)
    end
  end
end
