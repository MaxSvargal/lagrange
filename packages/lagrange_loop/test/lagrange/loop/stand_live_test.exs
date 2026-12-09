defmodule Lagrange.Loop.StandLiveTest do
  # protects: coding-loop/FR-2190 a live stand run needs a budget and halts on the call that passes it
  use Lagrange.Loop.Case, async: true

  @moduletag timeout: 300_000

  alias Lagrange.Loop.Stand.Catalog

  setup do
    LagrangeTestKit.Shell.capture()
  end

  @tag scenario: "coding-loop/FR-2190/S1"
  test "a live run without a budget refuses before any agent starts" do
    error =
      assert_raise Mix.Error, fn ->
        Mix.Tasks.Lagrange.Stand.run(["run", "limit_refused", "--live"])
      end

    assert error.message =~ "--budget"
    refute_received {:mix_shell, :info, _}
  end

  @tag scenario: "coding-loop/FR-2190/S2"
  test "the call that takes the spend past the budget halts the run", %{dir: dir} do
    scenario = %{
      Catalog.fetch("empty_resumed_turn")
      | script: [%{calls: [1000, 1000, 1000, 1000], output: 0}]
    }

    prices = %{"opus" => %{input: 400.0}, "sonnet" => %{input: 400.0}}
    sup = start_supervised!(Supervisor.child_spec(Task.Supervisor, id: make_ref()))

    result = Catalog.run(scenario, dir, sup: sup, live: [prices: prices, budget: 1.0])

    assert result.result == :budget
    assert result.usd == 1.2
    assert result.failure =~ "budget: spent 1.2 of 1.0 USD"
  end

  @tag scenario: "coding-loop/FR-2190/S2"
  test "a live run prices its one coder model by the model table", %{dir: dir} do
    scenario = %{
      Catalog.fetch("empty_resumed_turn")
      | script: [%{calls: [1000, 1000, 1000, 1000], output: 0}]
    }

    sup = start_supervised!(Supervisor.child_spec(Task.Supervisor, id: make_ref()))
    live = [prices: %{}, budget: 1.0, model: "haiku"]

    result = Catalog.run(scenario, dir, sup: sup, live: live)

    assert result.usd == 0.0004
    refute result.result in [:budget, :unpriced]
    assert Lagrange.Loop.Stand.Live.refusal(1.0, ["mythic-9"], %{}, nil, []) =~ "no price"
  end
end
