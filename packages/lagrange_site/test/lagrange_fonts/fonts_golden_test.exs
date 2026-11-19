defmodule LagrangeFonts.FontsGoldenTest do
  @moduledoc """
  What `LagrangeFonts.Fonts` and `LagrangeFonts.FontLicence` return, held to a
  golden file so moving a block of either to a sibling module changes nothing.
  `GOLDEN_RECORD=1` rewrites it.
  """
  # guards: LagrangeFonts.Fonts, LagrangeFonts.FontLicence
  use ExUnit.Case, async: true

  alias LagrangeFonts.FontLicence
  alias LagrangeFonts.Fonts

  @fixtures Path.expand("../fixtures/fonts", __DIR__)
  @golden Path.expand("golden", __DIR__)

  @families ~w(Helvetica Helvetica-Neue Arial SF-Pro SF-Pro-Text SF-Pro-Display system-ui
               -apple-system Segoe-UI Sohne Graphik Circular Proxima-Nova Gotham Futura Avenir
               Avenir-Next Gill-Sans Franklin-Gothic Georgia Times Times-New-Roman Garamond
               Baskerville Didot Bodoni Menlo Monaco Consolas Courier Courier-New Inter Lora
               Roboto JetBrains-Mono Unheard-Of)
  @generics ~w(serif monospace cursive)

  # One line per answer, maps in key order, so the file reads the same on every VM.
  defp text(term),
    do:
      inspect(term,
        limit: :infinity,
        printable_limit: :infinity,
        custom_options: [sort_maps: true]
      )

  defp css(family, generic), do: ~s(body { font-family: "#{family}", #{generic}; })

  defp fonts_answers do
    for family <- @families, generic <- ["" | @generics], into: %{} do
      sheets = [
        if(generic == "", do: ~s(p { font-family: "#{family}"; }), else: css(family, generic))
      ]

      answer = %{
        choose: Fonts.choose(sheets),
        choose_empty_catalog: Fonts.choose(sheets, catalog: %{}),
        requested: Fonts.requested(sheets),
        hosting_candidates: Fonts.hosting_candidates(sheets, catalog: %{}),
        open?: Fonts.open?(family)
      }

      {"fonts/#{family}/#{generic}", text(answer)}
    end
    |> Map.put("fonts/none", text(Fonts.choose([])))
    |> Map.put("fonts/fallback_family", Fonts.fallback_family())
  end

  defp licence_answers do
    fonts = @fixtures |> File.ls!() |> Enum.reject(&String.ends_with?(&1, ".txt"))

    for name <- fonts,
        bytes = File.read!(Path.join(@fixtures, name)),
        {cut, input} <- [whole: bytes, half: binary_part(bytes, 0, div(byte_size(bytes), 2))],
        into: %{} do
      {"licence/#{name}/#{cut}", text(FontLicence.read(input))}
    end
  end

  test "the fonts chosen and the licences read equal the recorded answers" do
    Gatehouse.Tests.Golden.check("fonts", Map.merge(fonts_answers(), licence_answers()), @golden)
  end
end
