defmodule Lagrange.Metering.ImagePriceTest do
  @moduledoc """
  `Lagrange.ModelAccess.Consumption.image_price/2` (`metering/FR-027`): the credits charged
  convert back to the USD price within one rounding step.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Lagrange.ModelAccess.Consumption

  defp price, do: map(integer(0..100_000), &Decimal.div(&1, 100))

  @tag subject: "Lagrange.ModelAccess.Consumption/credits-times-credit-price-usd"
  property "credits times the credit price is the USD price, within 0.0001" do
    check all(
            input <- integer(0..200_000),
            text <- integer(0..20_000),
            thoughts <- integer(0..20_000),
            image <- integer(0..20_000),
            p_in <- price(),
            p_text <- price(),
            p_img <- price(),
            markup <- map(integer(1..400), &Decimal.div(&1, 100))
          ) do
      model = %{
        input_usd_per_mtok: p_in,
        output_text_usd_per_mtok: p_text,
        output_image_usd_per_mtok: p_img,
        markup: markup
      }

      {usd, credits} =
        Consumption.image_price(
          %{input: input, text: text, thoughts: thoughts, image: image},
          model
        )

      back = Decimal.mult(credits, Lagrange.Tenancy.Plans.usd_per_credit())
      assert Decimal.compare(Decimal.abs(Decimal.sub(back, usd)), Decimal.new("0.0001")) != :gt
      assert Decimal.compare(usd, 0) != :lt
    end
  end
end
