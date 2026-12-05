defmodule LagrangeTestKit.LawsUncoveredTest.DeskLaws do
  @moduledoc false
  use LagrangeTestKit.Laws, domains: [KitTest.Desk], register: false
end

defmodule LagrangeTestKit.LawsUncoveredTest.MemoLaws do
  @moduledoc false
  use LagrangeTestKit.Laws, domains: [KitTest.Memos], register: false
end

defmodule LagrangeTestKit.LawsUncoveredTest do
  @moduledoc """
  `testing/FR-1641`: a laws module names each resource no kit covers, and a
  module with no law at all fails.
  """
  # protects: testing/FR-1641
  use ExUnit.Case, async: true

  alias LagrangeTestKit.LawsUncoveredTest.{DeskLaws, MemoLaws}

  # Runs `module`'s tests the way the runner does: a test tagged `skip:` is
  # not called, any other one is. Answers each test's subject and outcome.
  defp run(module) do
    for test <- module.__ex_unit__().tests do
      outcome =
        case test.tags do
          %{skip: reason} when is_binary(reason) ->
            {:skipped, reason}

          _tags ->
            try do
              apply(module, test.name, [%{}])
              :passed
            rescue
              error -> {:failed, Exception.message(error)}
            end
        end

      {test.tags[:subject], outcome}
    end
  end

  @tag scenario: "testing/FR-1641/S1"
  test "an uncovered resource is skipped with its reason" do
    outcomes = run(DeskLaws)

    assert {"KitTest.Entry/actions_read_back", :passed} in outcomes
    assert {"KitTest.Entry/strict_holds", :passed} in outcomes
    assert_received {:law_ran, KitTest.ActionsKit, :actions_read_back, KitTest.Entry}

    assert [{:skipped, reason}] = for({"KitTest.Memo", outcome} <- outcomes, do: outcome)
    assert reason =~ "KitTest.Memo"
    assert reason =~ "KitTest.Unkitted"
    assert length(outcomes) == 3
  end

  @tag scenario: "testing/FR-1641/S2"
  test "a module with no law at all fails" do
    assert [{_subject, {:failed, message}}] = run(MemoLaws)
    assert message =~ "KitTest.Memos"
    assert message =~ "KitTest.Unkitted"
  end
end
