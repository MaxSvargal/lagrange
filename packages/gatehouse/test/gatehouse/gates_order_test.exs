defmodule Gatehouse.GatesOrderTest do
  @moduledoc "The first available slot goes to the likely fast failure (testing/FR-1219)."
  use ExUnit.Case, async: true

  alias Gatehouse.{Gates, Step}

  defp history(n) do
    for i <- 1..n,
        event <- [
          {"gate_step", %{step: "slow", seconds: 30, status: status(i)}},
          {"gate_step", %{step: "fast", seconds: 1, status: status(i)}},
          {"gate_run", %{steps: 2, status: if(status(i) == "ok", do: "passed", else: "failed")}}
        ] do
      {kind, data} = event

      %{
        "at" => i,
        "kind" => kind,
        "data" => Map.put(Map.new(data, fn {k, v} -> {to_string(k), v} end), "gate", "prepush")
      }
    end
  end

  defp status(i), do: if(rem(i, 5) == 0, do: "failed", else: "ok")

  defp run(history, needs \\ []) do
    parent = self()

    steps =
      for name <- ["slow", "fast"] do
        %Step{
          name: name,
          after: [],
          needs: if(name == "fast", do: needs, else: []),
          fix: {:edit, "x"},
          run: fn _ ->
            send(parent, {:ran, name})
            :ok
          end
        }
      end

    results =
      Gates.run(steps,
        max_parallel: 1,
        gate: :prepush,
        priorities: Gatehouse.Catches.priorities(history, :prepush)
      )

    assert Enum.map(results, &{&1.step.name, &1.status}) == [{"slow", :ok}, {"fast", :ok}]
    assert_received {:ran, first}
    assert_received {:ran, second}
    [first, second]
  end

  @tag scenario: "testing/FR-1219/S1"
  test "equal failure rates prefer the faster step without changing summary order" do
    assert run(history(50)) == ["fast", "slow"]
  end

  @tag scenario: "testing/FR-1219/S2"
  test "five runs leave declared order intact" do
    assert run(history(5)) == ["slow", "fast"]
  end

  @tag scenario: "testing/FR-1219/S3"
  test "a prerequisite wins over measured cost" do
    assert run(history(50), ["slow"]) == ["slow", "fast"]
  end
end
