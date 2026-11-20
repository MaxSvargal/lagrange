defmodule LagrangeFonts.FontSubstitutes do
  @moduledoc false

  # A proprietary or system face, and the open one chosen to stand in for it.
  # Closeness here means the metrics and the voice, not the outlines: a
  # substitute is a different typeface, and pretending otherwise is how a
  # layout that fit stops fitting.
  @substitutes %{
    "helvetica" => "Inter",
    "helvetica-neue" => "Inter",
    "arial" => "Inter",
    "sf-pro" => "Inter",
    "sf-pro-text" => "Inter",
    "sf-pro-display" => "Inter",
    "system-ui" => "Inter",
    "-apple-system" => "Inter",
    "segoe-ui" => "Inter",
    "sohne" => "Inter",
    "graphik" => "Public Sans",
    "circular" => "Manrope",
    "proxima-nova" => "Montserrat",
    "gotham" => "Montserrat",
    "futura" => "Jost",
    "avenir" => "Nunito Sans",
    "avenir-next" => "Nunito Sans",
    "gill-sans" => "Lato",
    "franklin-gothic" => "Work Sans",
    "georgia" => "Lora",
    "times" => "Source Serif 4",
    "times-new-roman" => "Source Serif 4",
    "garamond" => "EB Garamond",
    "baskerville" => "Libre Baskerville",
    "didot" => "Playfair Display",
    "bodoni" => "Playfair Display",
    "menlo" => "JetBrains Mono",
    "monaco" => "JetBrains Mono",
    "consolas" => "JetBrains Mono",
    "courier" => "Space Mono",
    "courier-new" => "Space Mono"
  }

  @doc false
  @spec for_key(String.t()) :: String.t() | nil
  def for_key(key), do: Map.get(@substitutes, key)
end
