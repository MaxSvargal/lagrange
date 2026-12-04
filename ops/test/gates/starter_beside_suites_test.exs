# protects: testing/FR-1363 - the starter check is its own push step, after the
# boundary step and beside the suites, which do not wait for it.
defmodule Ops.Gates.StarterBesideSuitesTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Gatehouse.Gates

  @held ["starter", "boundary.packages"]

  # The push gate's steps, each a stub that reports its start and end; `held`
  # ones wait for a release, and `outcomes` gives a step's result.
  defp steps(held, outcomes \\ %{}) do
    test = self()

    for step <- Gates.steps(:prepush) do
      run = fn _argv ->
        send(test, {:event, :start, step.name})

        if step.name in held do
          send(test, {:held, step.name, self()})
          receive(do: (:release -> :ok))
        end

        send(test, {:event, :end, step.name})
        Map.get(outcomes, step.name, :ok)
      end

      %{step | run: run, inputs: nil, slot: nil}
    end
  end

  defp release(pid), do: send(pid, :release)

  defp events(acc \\ []) do
    receive do
      {:event, kind, name} -> events([{kind, name} | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  @tag scenario: "testing/FR-1363/S1"
  test "S1 the suites start while the starter is held, which starts after the boundary step" do
    steps = steps(@held ++ ["affected"])
    task = Task.async(fn -> Gates.run(steps) end)

    assert_receive {:held, "boundary.packages", boundary}, 60_000
    refute_receive {:event, :start, "starter"}, 100
    release(boundary)

    assert_receive {:held, "starter", starter}, 60_000
    assert_receive {:held, "affected", suites}, 60_000
    release(suites)
    refute Task.yield(task, 100)

    release(starter)
    results = Task.await(task, 60_000)
    assert Enum.all?(results, &(&1.status == :ok))

    order = events()
    at = fn event -> Enum.find_index(order, &(&1 == event)) end
    assert at.({:end, "boundary.packages"}) < at.({:start, "starter"})
    assert at.({:start, "affected"}) < at.({:end, "starter"})
  end

  @tag scenario: "testing/FR-1363/S3"
  test "S3 a red starter fails the gate after the suites ran to their end" do
    steps = steps(["affected"], %{"starter" => {:error, "the starter did not boot"}})
    task = Task.async(fn -> Gates.run(steps) end)

    assert_receive {:held, "affected", suites}, 60_000
    assert_receive {:event, :end, "starter"}, 60_000
    release(suites)
    results = Task.await(task, 60_000)

    by_name = Map.new(results, &{&1.step.name, &1})
    assert by_name["affected"].status == :ok
    assert by_name["starter"].status == :failed

    summary = Gates.summary(results)
    assert summary =~ ~r/starter\s+FAILED/
    assert summary =~ Gates.fix_text(by_name["starter"].step.fix)

    capture_io(fn ->
      capture_io(:stderr, fn ->
        assert_raise Mix.Error, ~r/starter/, fn -> Gates.report("gate", results) end
      end)
    end)
  end

  @tag scenario: "testing/FR-1363/S4"
  test "S4 the push list holds a starter step and no compile-alone step" do
    steps = Ops.Gates.list(:prepush)
    names = Enum.map(steps, & &1.name)
    [suites] = Enum.filter(steps, & &1.suites)

    assert "starter" in names
    refute "packages compile alone" in names
    refute "starter" in suites.needs
    refute "packages compile alone" in suites.needs
    refute "starter" in Enum.map(Ops.Gates.list(:precommit), & &1.name)
  end
end
