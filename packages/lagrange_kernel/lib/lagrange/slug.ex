defmodule Lagrange.Slug do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  The hyphenated slug files and records are named by. Callers that cap
  the length or need a fallback for an empty slug apply it to the result.
  """
  @moduledoc tier: :public

  @doc "Downcased, each run of other than `[a-z0-9]` as `-`, trimmed of `-`."
  @spec hyphenate(String.t()) :: String.t()
  def hyphenate(text) do
    text
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/, "-")
    |> String.trim("-")
  end
end
