defmodule Mix.Tasks.Gatehouse.Limits do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Lists every limit's band and every row over its limit, with its owner"
  @moduledoc """
  Prints each `bookkeeping: [ratchets:]` entry with its band, and every doc
  byte row and complexity row over its limit with its size, row and owner,
  whichever diff caused it (`verification/FR-1092`), through
  `Gatehouse.Limits`. Writes nothing and never fails.

      mix gatehouse.limits
  """

  use Mix.Task

  @impl Mix.Task
  def run(argv), do: Gatehouse.Limits.main(argv)
end
