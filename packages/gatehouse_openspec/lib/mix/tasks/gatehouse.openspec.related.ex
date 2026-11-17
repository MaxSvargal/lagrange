defmodule Mix.Tasks.Gatehouse.Openspec.Related do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Lists open changes and living requirements related to some words"
  @moduledoc """
  Ranks open changes and living requirements by the overlap of the words
  with their text, each term weighted by its inverse document frequency
  (`verification/FR-1306`). Run it before drafting a change.

      mix gatehouse.openspec.related "warm slot pool" [--top 10]
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, words} = OptionParser.parse!(argv, strict: [top: :integer])

    if words == [],
      do: Mix.raise("usage: mix gatehouse.openspec.related WORDS [--top N]")

    Gatehouse.OpenSpec.Related.rank(
      Gatehouse.Config.root(),
      Enum.join(words, " "),
      opts[:top] || 10
    )
    |> Enum.each(fn line -> Mix.shell().info(line) end)
  end
end
