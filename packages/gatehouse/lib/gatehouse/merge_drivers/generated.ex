defmodule Gatehouse.MergeDrivers.Generated do
  @moduledoc """
  The `regenerate` merge driver (`landing/FR-017`). It keeps the base's text of what a
  writer writes and merges the text outside a generated Ash region, so a conflict there
  stays a conflict. `priv/regenerate_merge.exs` loads it from source in a checkout with
  no build.
  """

  @region ~r/(<!-- ash-derived:start[^\n]*\n).*?(?=<!-- ash-derived:end -->)/s

  @doc "The text no writer writes, `nil` for a file without a generated Ash region."
  @spec frame(String.t()) :: String.t() | nil
  def frame(text), do: if(text =~ @region, do: put(text, ""))

  @doc "Merges the files `%O %A %B` into `%A`; answers git's exit code."
  @spec main([Path.t()]) :: non_neg_integer()
  def main([base, ours, theirs]) do
    case Regex.run(@region, File.read!(base), return: :index) do
      nil ->
        File.cp!(base, ours)
        0

      [{from, length}, {_, marker}] ->
        region = base |> File.read!() |> binary_part(from + marker, length - marker)
        for file <- [ours, theirs], do: File.write!(file, file |> File.read!() |> put(region))
        {_, status} = System.cmd("git", ["merge-file", "-q", ours, base, theirs])
        min(status, 1)
    end
  end

  defp put(text, region),
    do: Regex.replace(@region, text, fn _, marker -> marker <> region end, global: false)
end
