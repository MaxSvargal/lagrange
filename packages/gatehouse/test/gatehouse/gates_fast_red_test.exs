defmodule Gatehouse.GatesFastRedTest do
  @moduledoc """
  `testing/FR-1321`: a prepush step that fails fast and needs only `compile`
  ends the run as a cheap red does, whether or not the measured stage names
  it. The stub steps are real functions on short real timers; the limit is
  a fraction of a second so the slow case does not wait a minute.
  """
  # protects: testing/FR-1321, a fast judged red that lets later steps run on when the measured stage is empty
  use ExUnit.Case, async: true

  alias Gatehouse.{Config, Gates, Result, Step}

  @limit 0.3

  setup do
    Config.put_scoped(:cheap_env, %{"GATEHOUSE_CHEAP_STEP_SECONDS" => "#{@limit}"})
  end

  defp step(name, opts) do
    test = self()
    sleep = Keyword.get(opts, :sleep, 0)
    outcome = Keyword.get(opts, :outcome, :ok)

    %Step{
      name: name,
      fix: nil,
      needs: Keyword.get(opts, :needs, ["compile"]),
      run: fn _ ->
        send(test, {:started, name})

        receive do
          :never -> :ok
        after
          sleep -> :ok
        end

        outcome
      end
    }
  end

  # `compile`, a rehearsal-like judge needing only compile, a slow step
  # beside it, and `affected`, which waits for the slow one.
  defp gate(judge) do
    [
      step("compile", needs: []),
      Map.put(step("loop.rehearsal", judge), :name, "loop.rehearsal"),
      step("boundary", sleep: 800),
      step("affected", needs: ["boundary"])
    ]
  end

  defp by_name(results), do: Map.new(results, &{&1.step.name, &1})

  @tag scenario: "testing/FR-1321/S1"
  test "a red rehearsal with an empty stage ends the run" do
    {micros, results} =
      :timer.tc(fn ->
        Gates.run(gate(outcome: {:error, "no rehearsal for: a"}, sleep: 50), fast_red: @limit)
      end)

    r = by_name(results)
    assert %Result{status: :failed} = r["loop.rehearsal"]

    assert %Result{status: :blocked, kind: :cheap_red, blocked_by: ["loop.rehearsal"]} =
             r["boundary"]

    assert %Result{status: :blocked, kind: :cheap_red, blocked_by: ["loop.rehearsal"]} =
             r["affected"]

    assert micros < 3_000_000
    refute_received {:started, "affected"}
  end

  @tag scenario: "testing/FR-1321/S2"
  test "a red after the limit stops nothing" do
    results =
      Gates.run(
        [
          step("compile", needs: []),
          step("loop.rehearsal", outcome: {:error, "late"}, sleep: 500),
          step("later", needs: ["compile"], sleep: 800)
        ],
        fast_red: @limit
      )

    r = by_name(results)
    assert %Result{status: :failed} = r["loop.rehearsal"]
    assert %Result{status: :ok} = r["later"]
  end

  @tag scenario: "testing/FR-1321/S3"
  test "a red that needs more than compile stops nothing" do
    results =
      Gates.run(
        [
          step("compile", needs: []),
          step("deps.sync", needs: ["compile"]),
          step("judge", needs: ["compile", "deps.sync"], outcome: {:error, "x"}),
          step("later", needs: ["compile"], sleep: 400)
        ],
        fast_red: @limit
      )

    r = by_name(results)
    assert %Result{status: :failed} = r["judge"]
    assert %Result{status: :ok} = r["later"]
  end

  @tag scenario: "testing/FR-1321/S4"
  test "the whole run on request has no fast red limit" do
    assert Gatehouse.Gates.Cheap.fast_red(:prepush, []) == nil

    stops = %{"GATEHOUSE_CHEAP_STEP_SECONDS" => "#{@limit}", "GATEHOUSE_KEEP_GOING" => "0"}
    Config.put_scoped(:cheap_env, stops)
    assert Gatehouse.Gates.Cheap.fast_red(:prepush, []) == @limit
    assert Gatehouse.Gates.Cheap.fast_red(:prepush, all: true) == nil

    Config.put_scoped(:cheap_env, Map.put(stops, "GATEHOUSE_CHEAP_STOP", "0"))
    assert Gatehouse.Gates.Cheap.fast_red(:prepush, []) == nil

    assert Gatehouse.Gates.Cheap.fast_red(:precommit, []) == nil

    results = Gates.run(gate(outcome: {:error, "x"}, sleep: 50), fast_red: nil)
    assert %Result{status: :ok} = by_name(results)["affected"]
    assert_received {:started, "boundary"}
  end
end
