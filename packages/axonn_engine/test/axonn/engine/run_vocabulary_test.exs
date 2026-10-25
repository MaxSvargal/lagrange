defmodule Axonn.Engine.RunVocabularyTest do
  @moduledoc """
  `agents/FR-542/S1` -- the run names no product word.
  """
  use ExUnit.Case, async: true

  alias Axonn.Engine.Run

  @words ~w(brief render design_request items shape sandbox project_plan route_facts)
  @kept [:route_facts]

  defp names do
    attributes = for %{name: name} <- Ash.Resource.Info.attributes(Run), name not in @kept, do: name
    actions = for %{name: name} <- Ash.Resource.Info.actions(Run), do: name

    interfaces =
      for %{resource: Run, definitions: definitions} <-
            Ash.Domain.Info.resource_references(Axonn.Engine),
          %{name: name} <- definitions,
          do: name

    attributes ++ actions ++ interfaces
  end

  @tag subject: "agents/FR-542/S1"
  test "agents/FR-542/S1 -- the run's attributes, actions and interfaces name no product word" do
    named = for name <- names(), word <- @words, String.contains?(to_string(name), word), do: name
    assert named == []
  end
end
