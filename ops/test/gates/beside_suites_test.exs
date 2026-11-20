defmodule Ops.Gates.BesideSuitesTest do
  @moduledoc "Lagrange's push gate runs the steps the suites do not read beside them (`testing/FR-1115`)."
  use ExUnit.Case, async: true

  alias Gatehouse.Gates

  # The build writers the suites step waits for whole. `boundary.packages`
  # reports each package, so the lanes wait only for the packages they read
  # (`testing/FR-1124`, `test/gates/suites_wait_test.exs`), not for the step.
  @writers ["packages compile alone", "gettext", "ash_codegen"]

  setup do
    test = self()

    steps =
      for step <- Ops.Gates.list(:prepush) do
        run = fn _argv ->
          send(test, {:event, :start, step.name})

          if step.suites,
            do:
              (
                send(test, {:held, self()})
                receive(do: (:release -> :ok))
              )

          send(test, {:event, :end, step.name})
          :ok
        end

        %{step | run: run, inputs: nil, slot: nil}
      end

    {:ok, steps: steps}
  end

  defp events(acc \\ []) do
    receive do
      {:event, kind, name} -> events([{kind, name} | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  @tag scenario: "testing/FR-1115/S1"
  test "S1 the suites need compile and the build writers, and the other steps run beside them", %{
    steps: steps
  } do
    [affected] = Enum.filter(steps, & &1.suites)
    assert Enum.sort(affected.needs) == Enum.sort(["compile" | @writers])

    task = Task.async(fn -> Gates.run(steps) end)
    assert_receive {:held, suites}, 60_000

    for name <- ["sobelow", "deps.audit", "openspec.check"],
        do: assert_receive({:event, :end, ^name}, 60_000)

    send(suites, :release)
    results = Task.await(task)
    assert Enum.all?(results, &(&1.status == :ok))
    assert Enum.map(results, & &1.step.name) == Enum.map(steps, & &1.name)
  end

  @tag scenario: "testing/FR-1115/S2"
  test "S2 each build writer ends before the suites start, and the stages after them wait", %{
    steps: steps
  } do
    task = Task.async(fn -> Gates.run(steps) end)
    assert_receive {:held, suites}, 60_000
    refute_receive {:event, :start, "test.quarantine"}, 100
    send(suites, :release)
    Task.await(task)

    order = events()
    at = fn event -> Enum.find_index(order, &(&1 == event)) end

    for name <- @writers, do: assert(at.({:end, name}) < at.({:start, "affected"}))

    assert at.({:start, "test.quarantine"}) > at.({:end, "affected"})
    assert at.({:start, "test.quarantine"}) > at.({:end, "sobelow"})
  end

  @tag scenario: "testing/FR-1115/S3"
  test "S3 every step that starts a build or a script, and does not slot itself, holds a slot" do
    slotted = for step <- Ops.Gates.list(:prepush), step.slot == "step", do: step.name

    for name <- [
          "packages compile alone",
          "gettext",
          "ash_codegen",
          "ansible_lint",
          "role_render",
          "canary"
        ],
        do: assert(name in slotted)

    refute "sobelow" in slotted
    refute "boundary.packages" in slotted
  end

  @tag scenario: "testing/FR-009/S4"
  test "testing/FR-009/S4 neither gate runs the seed repeat" do
    for gate <- [:precommit, :prepush],
        do: refute("package_repeat" in Enum.map(Ops.Gates.list(gate), & &1.name))
  end
end
