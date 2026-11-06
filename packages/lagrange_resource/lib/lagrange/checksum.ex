defmodule Lagrange.Checksum do
  @moduledoc """
  The content digest the platform names and compares bytes by: SHA-256 as
  lowercase hex.
  """
  @moduledoc tier: :public

  use Boundary, top_level?: true, check: [in: false, out: false]

  @doc "The lowercase hex SHA-256 of `data`."
  @spec sha256(iodata()) :: String.t()
  def sha256(data), do: :sha256 |> :crypto.hash(data) |> Base.encode16(case: :lower)
end
