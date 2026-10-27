defmodule Lagrange.Engine.VocabularyTest do
  @moduledoc """
  A vocabulary refuses an unlisted word on write, reads any stored one, folds
  case, and gives every value its own label and a longer description
  (`engine/FR-475`, `agents/give-the-vocabularies-a-type/S2`, `S5`).
  """
  use ExUnit.Case, async: true

  alias Lagrange.Engine.{Pipelines, Role, TerminalCause}

  @vocabularies [Role, TerminalCause]

  @tag subject: "Lagrange.Engine.Vocabulary.cast_input/2#listed"
  test "every listed value casts from its atom, its string and any case of it" do
    for type <- @vocabularies, value <- type.values() do
      text = Atom.to_string(value)
      assert text == String.downcase(text)

      for input <- [value, text, String.upcase(text), String.capitalize(text)] do
        assert Ash.Type.cast_input(type, input, []) == {:ok, value},
               "#{inspect(type)} does not cast #{inspect(input)}"
      end
    end
  end

  @tag subject: "Lagrange.Engine.Vocabulary.cast_input/2#nil"
  test "nil stays nil rather than becoming a value" do
    for type <- @vocabularies, do: assert(Ash.Type.cast_input(type, nil, []) == {:ok, nil})
  end

  @tag subject: "Lagrange.Engine.Vocabulary.cast_input/2#unlisted"
  test "an unlisted word, another vocabulary's member or no name at all is refused" do
    refute Keyword.has_key?(Pipelines.role_values(), :ok)
    assert {:error, _} = Ash.Type.cast_input(Role, :ok, [])
    assert {:error, _} = Ash.Type.cast_input(Role, "ok", [])

    for type <- @vocabularies,
        input <- ["not_a_real_value_at_all", :axonn, 42, %{}, [], {:ok, :say}] do
      assert {:error, _} = Ash.Type.cast_input(type, input, []),
             "#{inspect(input)} cast to a #{inspect(type)}"
    end

    for role <- Role.values() do
      assert {:error, _} = Ash.Type.cast_input(TerminalCause, role, [])
    end

    for cause <- TerminalCause.values(), cause not in Role.values() do
      assert {:error, _} = Ash.Type.cast_input(Role, cause, [])
    end
  end

  @tag subject: "Lagrange.Engine.Vocabulary.cast_stored/2#listed"
  test "every listed value, retired roles included, reads from its stored string" do
    for type <- @vocabularies, value <- type.values() do
      assert Ash.Type.cast_stored(type, Atom.to_string(value), []) == {:ok, value}
    end

    assert Ash.Type.cast_stored(Role, nil, []) == {:ok, nil}
  end

  @tag subject: "Lagrange.Engine.Vocabulary.cast_stored/2#retired"
  test "a stored word the registry no longer lists still reads, with a label" do
    assert {:ok, :ok} = Ash.Type.cast_stored(Role, "ok", [])
    assert Role.label(:ok) == "Ok"
    assert {:ok, "ok"} = Ash.Type.dump_to_native(Role, :ok, [])
  end

  for vocabulary <- @vocabularies do
    @tag subject: "Lagrange.Engine.Vocabulary.label/1##{inspect(vocabulary)}"
    test "every #{inspect(vocabulary)} value has a written label and a longer description" do
      for value <- unquote(vocabulary).values() do
        label = unquote(vocabulary).label(value)
        description = unquote(vocabulary).description(value)

        assert is_binary(label) and label != "", "#{inspect(value)} has no label"
        refute label == mechanical(value), "#{inspect(value)}'s label is the default"
        assert is_binary(description), "#{inspect(value)} has no description"

        assert String.length(String.trim(description)) > String.length(label),
               "#{inspect(value)}'s description is no longer than its label"
      end
    end
  end

  @tag subject: "Lagrange.Engine.Vocabulary.label/1#unique"
  test "no two values of the vocabularies share a label" do
    labels = Enum.flat_map(@vocabularies, fn type -> Enum.map(type.values(), &type.label/1) end)

    assert labels -- Enum.uniq(labels) == []
  end

  defp mechanical(value) do
    value |> Atom.to_string() |> String.replace(~r([^A-Za-z]), " ") |> String.capitalize()
  end
end
