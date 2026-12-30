# protects: testing/FR-9173 a step silent past its silence is stopped and red with its name, and
# testing/FR-9174 a precommit under GATEHOUSE_PRECOMMIT_FIRST_RED=1 starts no step past its first red;
# testing/FR-12211 a sound step stopped for its silence on an overloaded seat, or a hung one never stopped there;
# plain ExUnit: the scheduler's timing is the behaviour, no table or property states it.
defmodule Gatehouse.GatesSilentStepTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Gatehouse.{Config, Gates, Step}
  alias Gatehouse.Gates.Cheap

  defp pause(ms) do
    receive do
      :never -> :ok
    after
      ms -> :ok
    end
  end

  defp step(name, run, opts \\ []),
    do: struct!(Step, [name: name, run: run, fix: {:edit, "x"}, after: []] ++ opts)

  @tag scenario: "testing/FR-9173/S1"
  test "a step that prints nothing past its silence is stopped and red with its name" do
    test = self()

    {results, output} =
      with_io(:stderr, fn ->
        Gates.run(
          [
            step("hung", fn _ ->
              send(test, {:hung, self()})
              pause(60_000)
            end),
            step("quick", fn _ -> :ok end)
          ],
          heartbeat_ms: 200,
          silent_ms: 600
        )
      end)

    assert_received {:hung, pid}
    refute Process.alive?(pid)
    [hung, quick] = results
    assert hung.status == :failed
    assert hung.message =~ ~r/^hung printed nothing for \d+ s, past its silence of 0 s/, output
    assert hung.seconds < 30
    assert quick.status == :ok
  end

  @tag scenario: "testing/FR-9173/S2"
  test "a step that prints within its silence runs to its end" do
    chatty =
      step("chatty", fn _ ->
        for _ <- 1..6 do
          IO.puts("tick")
          pause(200)
        end

        :ok
      end)

    {[result], _out} =
      with_io(fn -> Gates.run([chatty], heartbeat_ms: 200, silent_ms: 600) end)

    assert result.status == :ok
  end

  # A second step beside it: a step alone runs in the gate's own process, with no silence.
  defp busy(step),
    do:
      Gates.run([step, step("quick", fn _ -> :ok end)],
        heartbeat_ms: 200,
        silent_ms: 600,
        busy: fn _since -> true end
      )

  @tag scenario: "testing/FR-12211/S1"
  test "a step silent past its silence on a busy seat runs to its end" do
    assert [%{status: :ok}, %{status: :ok}] = busy(step("late", fn _ -> pause(1_200) end))
  end

  @tag scenario: "testing/FR-12211/S2"
  test "a step that hangs on a busy seat is stopped after four silences" do
    {[hung, _quick], _output} =
      with_io(:stderr, fn -> busy(step("hung", fn _ -> pause(60_000) end)) end)

    assert hung.status == :failed
    assert hung.message =~ "past its silence of 2 s"
    assert hung.seconds >= 2.4
    assert hung.seconds < 30
  end

  @tag scenario: "testing/FR-9174/S1"
  test "a precommit's first red starts no later step under GATEHOUSE_PRECOMMIT_FIRST_RED=1" do
    steps = [
      step("red", fn _ -> {:error, "found"} end),
      step("later", fn _ -> :ok end, after: ["red"])
    ]

    Config.put_scoped(:env, %{
      "GATEHOUSE_PRECOMMIT_FIRST_RED" => "1",
      "GATEHOUSE_KEEP_GOING" => "0"
    })

    stage = Cheap.stage(:precommit, ".", steps)
    assert stage == ["red", "later"]
    cheap = Cheap.stop(stage, [])

    {[red, later], _out} = with_io(:stderr, fn -> Gates.run(steps, cheap: cheap) end)

    assert red.status == :failed
    assert later.status == :blocked and later.kind == :cheap_red and later.blocked_by == ["red"]
  end

  @tag scenario: "testing/FR-9174/S2"
  test "without the switch a precommit has no stage and goes on past its red" do
    Config.put_scoped(:env, %{"GATEHOUSE_KEEP_GOING" => "0"})
    assert Cheap.stage(:precommit, ".", [step("red", fn _ -> :ok end)]) == []
  end
end
