defmodule Lagrange.Engine.ProjectPlan.ShapeTest do
  @moduledoc """
  `ProjectPlan.Shape` is the plan's only reader (`agents/FR-266`). The oracle is the generator: it knows which items it built valid, so
  the expected keep-or-drop is never computed by the code under test.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Lagrange.Engine.ProjectPlan.Shape

  @key_chars Enum.concat([?a..?z, ?0..?9, [?_]])

  # Half the keys from a pool of three, so a part often repeats a key.
  defp key_gen, do: one_of([member_of(~w(home menu booking)), fresh_key_gen()])

  defp fresh_key_gen do
    gen all(
          first <- member_of(Enum.to_list(?a..?z)),
          rest <- list_of(member_of(@key_chars), max_length: 8)
        ) do
      List.to_string([first | rest])
    end
  end

  defp label_gen, do: string(:alphanumeric, min_length: 1, max_length: 12)

  defp valid_item_gen do
    gen all(
          key <- key_gen(),
          label <- label_gen(),
          detail <- one_of([constant(nil), string(:printable, max_length: 10)])
        ) do
      %{"key" => key, "label" => label, "detail" => detail}
    end
  end

  defp broken_item_gen do
    one_of([
      map(label_gen(), &%{"label" => &1}),
      map(key_gen(), &%{"key" => &1}),
      map(label_gen(), &%{"key" => "Not A Key", "label" => &1}),
      map(key_gen(), &%{"key" => &1, "label" => "   "}),
      map(key_gen(), &%{"key" => &1, "label" => "see lib/app/entry.ex"}),
      constant("not an item"),
      constant(42)
    ])
  end

  defp item_gen, do: one_of([valid_item_gen(), broken_item_gen()])

  defp raw_plan_gen do
    gen all(
          parts <- list_of(member_of(Shape.parts()), max_length: 8),
          items <- list_of(list_of(item_gen(), max_length: 6), length: length(parts))
        ) do
      parts |> Enum.zip(items) |> Map.new()
    end
  end

  # Mixing atom and string keys, as a decoded reply and a hand-built map do.
  defp reorder(plan) do
    plan
    |> Enum.reverse()
    |> Map.new(fn {part, items} ->
      {part, Enum.map(items, &(&1 |> Enum.reverse() |> Map.new()))}
    end)
  end

  @tag subject: "Lagrange.Engine.ProjectPlan.Shape.normalise/1#partition"
  property "every input item is kept or dropped, and none is both or lost" do
    check all(raw <- raw_plan_gen()) do
      {plan, dropped} = Shape.normalise(raw)

      for {part, items} <- raw do
        kept = length(plan[part])
        gone = Enum.count(dropped, &(&1["part"] == part))
        assert kept + gone == length(items), "part #{part}: #{kept} + #{gone} != #{length(items)}"
      end
    end
  end

  @tag subject: "Lagrange.Engine.ProjectPlan.Shape.normalise/1#unique"
  property "no kept part holds a duplicate or an invalid key" do
    check all(raw <- raw_plan_gen()) do
      {plan, _dropped} = Shape.normalise(raw)

      for {_part, items} <- plan do
        keys = Enum.map(items, & &1["key"])
        assert keys == Enum.uniq(keys)
        assert Enum.all?(keys, &Regex.match?(~r/^[a-z][a-z0-9_]{0,39}$/, &1))
        assert Enum.all?(items, &(String.trim(&1["label"]) != ""))
      end
    end
  end

  @tag subject: "Lagrange.Engine.ProjectPlan.Shape.normalise/1#kept"
  property "a valid, unique item is always kept" do
    check all(raw <- raw_plan_gen()) do
      {plan, _dropped} = Shape.normalise(raw)

      for {part, items} <- raw do
        expected =
          items
          |> Enum.filter(&(is_map(&1) and match?(%{"key" => _, "label" => _}, &1)))
          |> Enum.filter(&Regex.match?(~r/^[a-z][a-z0-9_]{0,39}$/, &1["key"]))
          |> Enum.reject(&(String.trim(&1["label"]) == "" or &1["label"] =~ "/"))
          |> Enum.uniq_by(& &1["key"])
          |> Enum.map(& &1["key"])

        assert Enum.map(plan[part], & &1["key"]) == expected
      end
    end
  end

  @tag subject: "Lagrange.Engine.ProjectPlan.Shape.normalise/1#idempotent"
  property "normalise is idempotent" do
    check all(raw <- raw_plan_gen()) do
      {plan, _dropped} = Shape.normalise(raw)
      assert Shape.normalise(plan) == {plan, []}
    end
  end

  @tag subject: "Lagrange.Engine.ProjectPlan.Shape.digest/1"
  property "the digest does not depend on map order" do
    check all(raw <- raw_plan_gen()) do
      {plan, _dropped} = Shape.normalise(raw)
      assert Shape.digest(plan) == Shape.digest(reorder(plan))
    end
  end

  @tag subject: "Lagrange.Engine.ProjectPlan.Shape.normalise/1#duplicate"
  test "a duplicate key is dropped and named" do
    raw = %{
      "pages" => [
        %{"key" => "home", "label" => "Home"},
        %{"key" => "home", "label" => "Home again"}
      ]
    }

    assert {%{"pages" => [%{"key" => "home", "label" => "Home"}]},
            [%{"part" => "pages", "reason" => "duplicate_key"}]} = Shape.normalise(raw)
  end

  @tag subject: "Lagrange.Engine.ProjectPlan.Shape.normalise/1#not_a_plan"
  test "what is not a plan is an empty plan, named" do
    assert {plan, [%{"reason" => "not_a_plan"}]} = Shape.normalise("garbled")
    assert plan == Shape.empty()
  end

  @tag subject: "Lagrange.Engine.ProjectPlan.Shape"
  test "the contract shape names every part" do
    shape = Shape.contract_shape()
    assert shape[:name] == "plan"
    for part <- Shape.parts(), do: assert(shape[:shape] =~ ~s("#{part}"))
  end
end
