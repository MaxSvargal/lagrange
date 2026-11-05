defmodule Ops.Gates.StaticIndependenceTest do
  @moduledoc "A push gate's static checks do not wait on each other (`testing/FR-939`)."
  use ExUnit.Case, async: true

  alias Gatehouse.{Gates, Result}

  @failing ["deps.audit", "sobelow"]

  @tag subject: "testing/FR-939/S1"
  test "two static failures in one prepush run are both reported and no test stage starts" do
    test = self()
    steps = Ops.Gates.list(:prepush)
    stages = for s <- steps, Enum.any?(s.needs, &(&1 != "compile")), do: s.name

    steps =
      for step <- steps do
        run = fn _argv ->
          send(test, {:ran, step.name})
          if step.name in @failing, do: {:error, "#{step.name} failed on purpose"}, else: :ok
        end

        %{step | run: run, inputs: nil}
      end

    results = Gates.run(steps)
    by_name = Map.new(results, &{&1.step.name, &1})

    for name <- @failing, do: assert(%Result{status: :failed} = by_name[name])

    summary = Gates.summary(results)

    for name <- @failing do
      assert summary =~ ~r/#{Regex.escape(name)}\s+FAILED/
      assert summary =~ Gates.fix_text(by_name[name].step.fix)
    end

    assert stages != []

    for name <- stages do
      assert %Result{status: :blocked} = by_name[name]
      refute_received {:ran, ^name}
    end

    refute Enum.any?(results, &(&1.status == :skipped))
  end
end
