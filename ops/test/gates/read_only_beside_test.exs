defmodule Ops.Gates.ReadOnlyBesideTest do
  @moduledoc "The read-only static steps of a gate run side by side (`testing/FR-1116`)."
  use ExUnit.Case, async: true

  alias Gatehouse.Gates

  @stages ["affected", "test.quarantine", "canary"]
  # Reads the tree and waits for nothing; `compile` waits for it (`gates/FR-026`), so it is not held.
  @first "worktree_check"

  defp held(steps, log) do
    test = self()

    for step <- steps do
      reads? = Ops.Gates.classes()[step.name] == :reads and step.name != @first

      run = fn _argv ->
        Agent.update(log, &[{:start, step.name} | &1])
        send(test, {:started, step.name})

        if reads?,
          do:
            (
              send(test, {:held, self()})
              receive(do: (:release -> :ok))
            )

        Agent.update(log, &[{:end, step.name} | &1])
        :ok
      end

      %{step | run: run, inputs: nil, slot: nil}
    end
  end

  defp static(gate), do: Enum.reject(Gatehouse.Gates.steps(gate), &(&1.name in @stages))

  @tag scenario: "deployment/FR-9364/S1"
  test "a guard that reads the diff alone needs no compile" do
    for step <- Ops.Gates.list(:precommit), step.name in ["readonly", "task_ledger"] do
      assert step.needs == ["deps_own"], step.name
    end
  end

  @tag scenario: "testing/FR-1116/S1"
  test "S1 every static step of both gates has a class, and every class names a step" do
    classes = Ops.Gates.classes()
    names = for gate <- [:precommit, :prepush], step <- static(gate), uniq: true, do: step.name

    assert names -- Map.keys(classes) == []
    assert Map.keys(classes) -- names == []
    assert Enum.all?(Map.values(classes), &(&1 in [:reads, :writes, :alone]))
  end

  for gate <- [:precommit, :prepush] do
    @gate gate

    @tag scenario: "testing/FR-1116/S2"
    test "S2 #{gate}: the read-only steps all run at once, and the rest keep their order" do
      # The class decides overlap, the cheap tier a barrier before it
      # (`testing/FR-1292`, graded in Gatehouse.GatesTierTest); with the tier
      # on, a held cheap reader would hold every other reader back.
      Gatehouse.Config.put_scoped(:env, %{"GATEHOUSE_TIERS" => "off"})
      log = start_supervised!({Agent, fn -> [] end})
      steps = held(Gatehouse.Gates.steps(@gate), log)

      reads =
        for s <- steps, Ops.Gates.classes()[s.name] == :reads, s.name != @first, do: s.name

      task = Task.async(fn -> Gates.run(steps) end)

      for name <- reads, do: assert_receive({:started, ^name}, 30_000)

      for _ <- reads do
        assert_receive {:held, pid}, 30_000
        send(pid, :release)
      end

      results = Task.await(task, 30_000)
      assert Enum.all?(results, &(&1.status == :ok))

      order = log |> Agent.get(& &1) |> Enum.reverse()
      at = fn kind, name -> Enum.find_index(order, &(&1 == {kind, name})) end
      writers = for s <- steps, Ops.Gates.classes()[s.name] == :writes, do: s.name
      chained = Enum.filter(writers, &(&1 not in ["boundary.packages", "gettext", "ash_codegen"]))

      for {a, b} <- Enum.zip(chained, tl(chained)),
          do: assert(at.(:end, a) < at.(:start, b), "#{b} started before #{a} ended")

      for name <- reads -- ["dead_paths"],
          do: assert(at.(:end, "compile") < at.(:start, name))

      alone = for s <- steps, Ops.Gates.classes()[s.name] == :alone, do: s.name

      for alone_name <- alone,
          name <- reads -- ["dead_paths"],
          do: assert(at.(:end, alone_name) < at.(:start, name))
    end
  end
end
