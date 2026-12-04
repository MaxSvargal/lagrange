defmodule Lagrange.Db.PreflightNeedTest do
  @moduledoc """
  `mix lagrange.db.preflight --need N --deadline MIN` waits for free connections until its
  deadline and then names the holders by `application_name` (`testing/FR-1253`).
  """
  use ExUnit.Case, async: true

  alias Mix.Tasks.Lagrange.Db.Preflight, as: Task

  # A probe answering `readings` in turn, the last one again once they run out, and a clock
  # that moves one poll interval per sleep.
  defp stubs(readings) do
    {:ok, agent} = Agent.start_link(fn -> %{readings: readings, polls: 0, now: 0} end)

    probe = fn ->
      Agent.get_and_update(agent, fn %{readings: [reading | rest]} = state ->
        next = if rest == [], do: [reading], else: rest
        {reading, %{state | readings: next, polls: state.polls + 1}}
      end)
    end

    clock = fn -> Agent.get(agent, & &1.now) end
    sleep = fn ms -> Agent.update(agent, &%{&1 | now: &1.now + ms}) end
    polls = fn -> Agent.get(agent, & &1.polls) end

    {[probe: probe, clock: clock, sleep: sleep], polls}
  end

  describe "testing/FR-1253/S1" do
    @describetag scenario: "testing/FR-1253/S1"

    test "connections freed before the deadline let the preflight pass on the third poll" do
      {opts, polls} = stubs([{:ok, 6, []}, {:ok, 6, []}, {:ok, 20, []}])

      assert Task.await_free(16, [deadline_ms: 60_000, server: "db:5432"] ++ opts) == :ok
      assert polls.() == 3
    end
  end

  describe "testing/FR-1253/S2" do
    @describetag scenario: "testing/FR-1253/S2"

    test "at the deadline it fails naming the need, the free count and the holders" do
      holders = [
        {"lagrange-loop:run:a1", 200},
        {"lagrange-loop:run:b2", 140},
        {nil, 4},
        {"", 6}
      ]

      {opts, polls} = stubs([{:ok, 6, holders}])

      assert {:error, message} =
               Task.await_free(16, [deadline_ms: 15_000, server: "db:5432"] ++ opts)

      assert message =~ "16 connections needed"
      assert message =~ "6 free on db:5432"
      assert message =~ "lagrange-loop:run 340"
      assert message =~ "unnamed 10"
      assert polls.() > 1
    end
  end
end
