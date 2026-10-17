defmodule Axonn.Engine.Roles.PromptDeltaTest do
  @moduledoc """
  A resumed execute turn continues a session that holds what it was sent, so
  `PromptSections.build/3` sends it only what changed: for
  any set of sections and any subset of them changed between two turns, the
  resumed prompt carries exactly the changed sections and the directives not
  delivered before, and none of the rest.
  """
  use ExUnit.Case, async: true
  # guards: agents/FR-258 -- a resumed turn carries only what its session lacks
  use ExUnitProperties

  alias Axonn.Engine.Roles.Context
  alias Axonn.Engine.Roles.PromptSections
  alias Axonn.Engine.Stage

  @base "You are the planner. Build the plan for this run."

  property "the resumed prompt carries exactly the sections that changed" do
    check all(
            first <- input(),
            changed <- changes(),
            max_runs: 200
          ) do
      second = change(first, changed)

      {_sent, digests} = PromptSections.build(@base, context(first, nil), :execute)
      {resumed, _} = PromptSections.build(@base, context(second, digests), :execute)

      for {name, text} <- sections(second) do
        if text in Map.values(sections(first)) do
          refute String.contains?(resumed, text),
                 "the unchanged #{name} section was sent again:\n#{resumed}"
        else
          assert String.contains?(resumed, text),
                 "the changed #{name} section was not sent:\n#{resumed}"
        end
      end

      delivered = MapSet.new(Map.get(first, "directives", []), & &1["id"])

      for directive <- Map.get(second, "directives", []) do
        line = "- to the #{directive["role"]}: #{directive["body"]}"

        if MapSet.member?(delivered, directive["id"]) do
          refute String.contains?(resumed, line), "a delivered directive was repeated"
        else
          assert String.contains?(resumed, line), "a new directive was not sent"
        end
      end

      refute String.contains?(resumed, @base), "the resumed turn was sent its brief again"
    end
  end

  property "a stage with no digests on record is sent every section" do
    check all(input <- input(), max_runs: 50) do
      {resumed, _} = PromptSections.build(@base, context(input, :none), :execute)

      for {_name, text} <- sections(input), do: assert(String.contains?(resumed, text))
    end
  end

  # The sections a stage input yields, by name, as `build/3` appends them.
  defp sections(input) do
    context = context(input, nil)

    [
      materialized_design: PromptSections.with_materialized_design("", context),
      design_issues: PromptSections.with_design_issues("", context),
      conversation: PromptSections.with_conversation("", context)
    ]
    |> Enum.reject(fn {_name, text} -> text == "" end)
    |> Map.new()
  end

  # `nil` digests: the first turn, fresh. `:none`: a resumed turn on a stage
  # that recorded nothing. A map: a resumed turn after the first one.
  defp context(input, digests) do
    resumed? = digests != nil
    sent = if is_map(digests), do: digests

    %Context{
      run: %{id: "run", render: nil, items: []},
      scope: nil,
      role_module: nil,
      stage: %Stage{
        role: :planner,
        input: input,
        harness_session_id: if(resumed?, do: "session"),
        continuations: 0,
        sent_sections: sent
      },
      resumed?: resumed?,
      resumed_from: if(resumed?, do: :pause)
    }
  end

  defp input do
    gen all(
          design? <- boolean(),
          issues <- list_of(word(), max_length: 3),
          asked <- list_of(word(), max_length: 3),
          directives <- list_of(word(), max_length: 3)
        ) do
      %{}
      |> put_if(design?, "materialized_design", %{"environment_id" => "env"})
      |> put_if(issues != [], "design_issues", Enum.map(issues, &issue/1))
      |> put_if(asked != [], "conversation", Enum.map(asked, &turn/1))
      |> put_if(directives != [], "directives", Enum.map(directives, &directive/1))
    end
  end

  defp changes do
    gen all(
          issues? <- boolean(),
          conversation? <- boolean(),
          design? <- boolean(),
          said <- list_of(word(), max_length: 2)
        ) do
      %{issues?: issues?, conversation?: conversation?, design?: design?, said: said}
    end
  end

  # Moves the chosen sections and delivers new directives.
  defp change(input, changed) do
    input
    |> change_if(changed.issues?, "design_issues", &[issue("moved") | &1])
    |> change_if(changed.conversation?, "conversation", &(&1 ++ [turn("moved")]))
    |> toggle_if(changed.design?, "materialized_design", %{"environment_id" => "env"})
    |> Map.update("directives", Enum.map(changed.said, &directive/1), fn delivered ->
      delivered ++ Enum.map(changed.said, &directive/1)
    end)
    |> then(fn input ->
      if input["directives"] == [], do: Map.delete(input, "directives"), else: input
    end)
  end

  defp change_if(input, false, _key, _fun), do: input
  defp change_if(input, true, key, fun), do: Map.put(input, key, fun.(Map.get(input, key, [])))

  defp toggle_if(input, false, _key, _value), do: input

  defp toggle_if(input, true, key, value) do
    if Map.has_key?(input, key), do: Map.delete(input, key), else: Map.put(input, key, value)
  end

  defp put_if(map, true, key, value), do: Map.put(map, key, value)
  defp put_if(map, false, _key, _value), do: map

  defp word, do: string(:alphanumeric, min_length: 3, max_length: 12)

  defp issue(word), do: %{"rule" => "nested_form", "detail" => "form #{word} in a form"}
  defp turn(word), do: %{"instruction" => "add a #{word} page", "ended" => "completed"}

  defp directive(word) do
    %{
      "id" => Ecto.UUID.generate(),
      "role" => "planner",
      "body" => "make it #{word} #{System.unique_integer([:positive])}"
    }
  end
end
