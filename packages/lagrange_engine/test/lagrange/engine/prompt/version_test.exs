defmodule Lagrange.Engine.Prompt.VersionTest do
  @moduledoc """
  Prompt versions (`agents/FR-280`):
  which texts `Publish.problems/3` accepts and which it refuses.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Lagrange.Engine.Prompt.Publish
  alias Lagrange.Engine.Prompt.Subject

  @tag subject: "Lagrange.Engine.Prompt.Publish/every-subject-s-shipped-text"
  test "every subject's shipped text is a version the problems check accepts" do
    for subject <- Subject.all() do
      shipped = Subject.shipped(subject)
      assert Publish.problems(subject, shipped.identity, shipped.methods) == [], subject
    end
  end

  # Prose with no word the composition rule reads as an instruction about the product.
  @prose ["Read the instruction.", "Then answer.", "Keep it short.", "Say what you did."]

  # A method for one call: prose, any of the declared variables, and each
  # required slot exactly once, in any order.
  defp method(%{variables: variables, slots: slots}) do
    gen all(
          prose <- list_of(member_of(@prose), min_length: 1),
          used <- used(variables),
          order <- integer()
        ) do
      parts =
        Enum.map(prose, &{:text, &1}) ++
          Enum.map(Enum.reject(used, &(&1 in slots)), &{:text, "{{ #{&1} }}"}) ++
          Enum.map(slots, &{:slot, &1})

      parts
      |> Enum.sort_by(fn part -> :erlang.phash2({part, order}) end)
      |> Enum.map_join("\n\n", fn
        {:text, text} -> text
        {:slot, :task} -> "{% task %}The objective.{% endtask %}"
        {:slot, slot} -> "{{ #{slot} }}"
      end)
    end
  end

  defp used([]), do: constant([])
  defp used(variables), do: list_of(member_of(variables), max_length: 4)

  @tag subject: "Lagrange.Engine.Prompt.Publish/any-version-using-only-declared"
  property "any version using only declared variables and every slot is accepted" do
    check all(
            subject <- member_of(Subject.all()),
            {:ok, declaration} = Subject.declaration(subject),
            methods <-
              fixed_map(Map.new(declaration.calls, fn {call, rules} -> {call, method(rules)} end)),
            identity <- string(:alphanumeric, min_length: 1)
          ) do
      identity = if declaration.identity?, do: identity
      assert Publish.problems(subject, identity, methods) == []
    end
  end
end
