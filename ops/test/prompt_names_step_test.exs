# guards: platform/FR-213, mix precommit runs the prompt_names step
defmodule Ops.PromptNamesStepTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  # The step scans every shipped prompt of the real tree through the file server; on a loaded
  # gate host that took over the default 60 s in 7 trains.
  @tag subject: "Ops.Gates.list/1/precommit-runs-prompt-names"
  @tag timeout: 600_000
  test "mix precommit runs prompt_names, and it reports what it finds without blocking" do
    step = Enum.find(Ops.Gates.list(:precommit), &(&1.name == "prompt_names"))

    assert step, "mix precommit has no prompt_names step"
    assert step.checks =~ "platform/FR-213"

    {result, output} = with_io(fn -> step.run.([]) end)

    case result do
      :ok -> assert output =~ "prompt_names: clean"
      {:warned, text} -> assert text =~ "prompt_names:"
    end
  end
end
