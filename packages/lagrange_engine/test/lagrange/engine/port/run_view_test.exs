defmodule Lagrange.Engine.Port.RunViewTest do
  @moduledoc """
  A run read with `RunView.fields/0` as its select answers the same view as
  the full row (`studio/FR-298`).
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Port.RunView

  @tag subject: "Lagrange.Engine.Port.RunView.from_run/1"
  property "from_run/1 on a run selected with fields/0 equals it on the full row" do
    attributes = Run |> Ash.Resource.Info.attributes() |> Enum.map(& &1.name)

    check all(values <- fixed_map(Map.new(attributes, &{&1, term()}))) do
      full = struct!(Run, values)
      selected = struct!(Run, Map.take(values, RunView.fields()))

      assert RunView.from_run(selected) == RunView.from_run(full)
    end
  end

  @tag subject: "Lagrange.Engine.Port.RunView.fields/0"
  test "fields/0 names only attributes of Run" do
    attributes = Run |> Ash.Resource.Info.attributes() |> Enum.map(& &1.name)
    assert RunView.fields() -- attributes == []
  end
end
