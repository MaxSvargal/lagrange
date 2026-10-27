defmodule Lagrange.ModelAccess.ImageModelTest do
  @moduledoc """
  `Lagrange.ModelAccess.ImageModel`: versioned, operator-published prices
  (`billing/FR-010`), seeded once.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.ModelAccess
  alias Lagrange.Operators

  defp operator(grant?) do
    {:ok, operator} =
      Operators.create_operator("op-#{System.unique_integer([:positive])}@example.com",
        authorize?: false
      )

    if grant?,
      do: Operators.grant_agent_configuration!(operator, authorize?: false),
      else: operator
  end

  defp attrs(overrides) do
    Map.merge(
      %{
        model: "test-image-#{System.unique_integer([:positive])}",
        label: "Test",
        sizes: [:"1K"],
        input_usd_per_mtok: Decimal.new("1.5"),
        output_text_usd_per_mtok: Decimal.new("7.5"),
        output_image_usd_per_mtok: Decimal.new("30"),
        note: "a note"
      },
      Map.new(overrides)
    )
  end

  @tag subject: "Lagrange.ModelAccess/republish-next-version-previous-stays"
  test "a republish is the next version, and the previous stays in history" do
    op = operator(true)
    first = ModelAccess.publish_image_model!(attrs([]), actor: op)
    second = ModelAccess.publish_image_model!(attrs(model: first.model, markup: 2), actor: op)

    assert {first.version, second.version} == {1, 2}
    assert Decimal.equal?(first.markup, 1)

    [current] =
      ModelAccess.current_image_models!(actor: op, query: [filter: [model: first.model]])

    assert current.id == second.id

    assert [2, 1] ==
             ModelAccess.image_model_history!(actor: op, query: [filter: [model: first.model]])
             |> Enum.map(& &1.version)
  end

  @tag subject: "Lagrange.ModelAccess/operator-configures-agents-adds-image"
  test "only an operator who configures agents adds an image model" do
    assert {:error, %Ash.Error.Forbidden{}} =
             ModelAccess.publish_image_model(attrs([]), actor: operator(false))

    assert {:error, %Ash.Error.Forbidden{}} = ModelAccess.publish_image_model(attrs([]))
  end

  @tag subject: "Lagrange.ModelAccess/size-outside-set-zero-markup"
  test "a size outside the set and a zero markup are refused" do
    op = operator(true)

    assert {:error, %Ash.Error.Invalid{}} =
             ModelAccess.publish_image_model(attrs(sizes: [:"8K"]), actor: op)

    assert {:error, %Ash.Error.Invalid{}} =
             ModelAccess.publish_image_model(attrs(markup: 0), actor: op)
  end
end
