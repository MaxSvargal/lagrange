defmodule Gatehouse.GatesMaxParallelTest do
  @moduledoc "`gates/FR-028`: `max_parallel:` caps the steps that run side by side."
  use ExUnit.Case, async: true

  # guards: gates/FR-028, the cap on side-by-side steps of a gate run

  alias Gatehouse.{Gates, Step}

  defp steps(test) do
    for n <- 1..6 do
      run = fn _argv ->
        send(test, {:started, self()})

        receive do
          :go -> :ok
        end
      end

      %Step{name: "s#{n}", run: run, fix: {:edit, "x"}, after: []}
    end
  end

  defp started do
    assert_receive {:started, pid}, 5000
    pid
  end

  test "a capped run holds at most that many steps at once and runs them all" do
    test = self()
    gate = Task.async(fn -> Gates.run(steps(test), max_parallel: 2) end)
    first = [started(), started()]

    last =
      Enum.reduce(1..4, first, fn _, [oldest | rest] ->
        refute_receive {:started, _}, 100
        send(oldest, :go)
        rest ++ [started()]
      end)

    refute_receive {:started, _}, 100
    Enum.each(last, &send(&1, :go))
    assert Enum.all?(Task.await(gate), &(&1.status == :ok))
  end

  test "an uncapped run starts every ready step at once" do
    test = self()
    gate = Task.async(fn -> Gates.run(steps(test)) end)
    pids = for _ <- 1..6, do: started()
    Enum.each(pids, &send(&1, :go))
    assert Enum.all?(Task.await(gate), &(&1.status == :ok))
  end
end
