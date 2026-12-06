# protects: coding-loop/FR-418 a watch tick's line names the functions the tick spent its time in
defmodule Lagrange.Loop.TickSamplerTest do
  use ExUnit.Case, async: true

  alias Lagrange.Loop.TickSampler
  alias Lagrange.Loop.Watch

  @tag subject: "Lagrange.Loop.TickSampler.name/1"
  test "a sample names the function the watch called and the innermost own frame" do
    stack = [
      {System, :cmd, 3, []},
      {Lagrange.Loop.Git, :run!, 2, []},
      {Lagrange.Loop.Inbox, :withdraw, 3, []},
      {Lagrange.Loop.Watch, :ticked, 3, []},
      {Lagrange.Loop.Watch, :tick, 2, []}
    ]

    assert TickSampler.name(stack) == "Lagrange.Loop.Inbox.withdraw/3>Lagrange.Loop.Git.run!/2"
    assert TickSampler.name(Enum.drop(stack, 2)) == "Lagrange.Loop.Inbox.withdraw/3"
    assert TickSampler.name(Enum.drop(stack, 3)) == "Lagrange.Loop.Watch.ticked/3"
    assert TickSampler.name([{System, :cmd, 3, []}]) == nil
  end

  @tag subject: "Lagrange.Loop.TickSampler.shares/3"
  test "shares sum a callee's frames and keep the top callees" do
    counts = %{
      "Lagrange.Loop.Locks.claim/2>Lagrange.Loop.Git.run/3" => 3,
      "Lagrange.Loop.Locks.claim/2>Gatehouse.Config.eval/1" => 2,
      "Lagrange.Loop.Reap.reap/1" => 4,
      "Lagrange.Loop.Watch.ticked/3" => 1
    }

    assert TickSampler.shares(counts, 20, 2) == [
             {"Lagrange.Loop.Locks.claim/2", 25},
             {"Lagrange.Loop.Reap.reap/1", 20}
           ]
  end

  @tag subject: "Lagrange.Loop.TickSampler.stop/2"
  test "the sampled process's own function leads with its share" do
    test = self()
    parked = spawn_link(fn -> park(test) end)
    assert_receive :parked

    sampler = TickSampler.start(parked, 1)
    assert [{"Lagrange.Loop.TickSamplerTest.park/1", 100}] = TickSampler.stop(sampler)
  end

  @tag subject: "Lagrange.Loop.Watch.summary/2"
  test "the tick line names the hot functions after the phase times" do
    decision = %{
      commit: "abc",
      start: [],
      plan: [],
      waiting: [],
      times: [tick: 9],
      hot: [{"Lagrange.Loop.Inbox.withdraw/3", 61}]
    }

    assert Watch.summary(decision) =~ "tick=9ms, hot Lagrange.Loop.Inbox.withdraw/3=61%"
  end

  def park(test) do
    send(test, :parked)

    receive do
      :never -> park(test)
    end
  end
end
