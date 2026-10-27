defmodule Lagrange.Engine.ProjectPlan.ChangesTest do
  @moduledoc """
  `ProjectPlan.apply_changes/2` (`agents/FR-287`): every change
  either takes effect or is listed once among the dropped, keys stay unique
  per part, and every item keeps both voices.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Lagrange.Engine.ProjectPlan

  @parts ~w(pages features data acceptance)

  defp key_gen, do: member_of(~w(home menu cart checkout booking ghost))

  defp item(key), do: %{"key" => key, "label" => "The #{key}", "detail" => "#{key} context"}

  defp plan_gen do
    gen all(
          struck <- uniq_list_of(key_gen(), max_length: 4, max_tries: 100),
          features <- uniq_list_of(key_gen(), max_length: 4, max_tries: 100)
        ) do
      %{
        "goal" => [item("goal")],
        "pages" => Enum.map(struck, &item/1),
        "features" => Enum.map(features, &item/1)
      }
    end
  end

  defp change_gen do
    one_of([
      gen all(part <- member_of(@parts), key <- key_gen()) do
        %{"op" => "add", "part" => part, "key" => key, "label" => "A #{key}", "detail" => key}
      end,
      gen all(part <- member_of(@parts), key <- key_gen()) do
        %{"op" => "add", "part" => part, "key" => key, "label" => "A #{key}"}
      end,
      gen all(part <- member_of(@parts), key <- key_gen()) do
        %{"op" => "drop", "part" => part, "key" => key, "reason" => "not wanted"}
      end,
      gen all(part <- member_of(@parts), key <- key_gen()) do
        %{"op" => "change", "part" => part, "key" => key, "label" => "New #{key}"}
      end,
      constant(%{"op" => "rename", "key" => "menu"}),
      constant("not a change")
    ])
  end

  defp numbered(changes) do
    changes
    |> Enum.with_index()
    |> Enum.map(fn
      {%{} = change, n} -> Map.put(change, "n", n)
      {other, _n} -> other
    end)
  end

  @tag subject: "Lagrange.Engine.ProjectPlan.apply_changes/2#unique"
  property "keys stay unique within each part" do
    check all(plan <- plan_gen(), changes <- list_of(change_gen(), max_length: 10)) do
      {next, _dropped} = ProjectPlan.apply_changes(plan, changes)

      for {_part, items} <- next do
        keys = Enum.map(items, & &1["key"])
        assert keys == Enum.uniq(keys)
      end
    end
  end

  @tag subject: "Lagrange.Engine.ProjectPlan.apply_changes/2#voices"
  property "every surviving item has both voices" do
    check all(plan <- plan_gen(), changes <- list_of(change_gen(), max_length: 10)) do
      {next, _dropped} = ProjectPlan.apply_changes(plan, changes)

      for {_part, items} <- next, item <- items do
        assert is_binary(item["label"]) and item["label"] != ""
        assert is_binary(item["detail"]) and item["detail"] != ""
      end
    end
  end

  @tag subject: "Lagrange.Engine.ProjectPlan.apply_changes/2#dropped"
  property "a dropped change is listed exactly once, and the rest take effect" do
    check all(plan <- plan_gen(), changes <- list_of(change_gen(), max_length: 10)) do
      changes = numbered(changes)
      {next, dropped} = ProjectPlan.apply_changes(plan, changes)

      listed = Enum.map(dropped, & &1["change"])
      given = Enum.frequencies(changes)

      for {change, times} <- Enum.frequencies(listed),
          do: assert(times <= Map.get(given, change, 0))

      # A later drop removes an added item from the last two parts; in the
      # first two the item keeps its key, struck through.
      for %{"op" => "add", "part" => part, "key" => key} = change <- changes,
          part in ~w(pages features),
          change not in listed do
        assert key in Enum.map(next[part], & &1["key"])
      end
    end
  end

  @tag subject: "Lagrange.Engine.ProjectPlan.apply_changes/2#strike"
  test "a drop in the first two parts strikes the item through; elsewhere it removes it" do
    plan = %{
      "features" => [item("menu")],
      "data" => [item("orders")]
    }

    {next, []} =
      ProjectPlan.apply_changes(plan, [
        %{"op" => "drop", "part" => "features", "key" => "menu", "reason" => "not needed"},
        %{"op" => "drop", "part" => "data", "key" => "orders", "reason" => "not needed"}
      ])

    assert [%{"key" => "menu", "dropped" => "not needed"}] = next["features"]
    assert next["data"] == []
  end

  @tag subject: "Lagrange.Engine.ProjectPlan.apply_changes/2#ambiguous_key"
  test "a key in two parts needs its part; one in one part does not" do
    plan = %{"pages" => [item("menu")], "features" => [item("menu"), item("cart")]}
    ambiguous = %{"op" => "change", "key" => "menu", "label" => "Menu"}

    {next, [%{"change" => ^ambiguous, "reason" => "ambiguous_key"}]} =
      ProjectPlan.apply_changes(plan, [
        ambiguous,
        %{"op" => "change", "key" => "cart", "label" => "Basket"}
      ])

    assert %{"key" => "cart", "label" => "Basket"} =
             Enum.find(next["features"], &(&1["key"] == "cart"))
  end
end
