defmodule Lagrange.Storage.Objects.Digest do
  @moduledoc """
  A collectable that hashes what streams into it, for checking a stored object
  without holding it (`assets/FR-016`). Collects into
  `%{byte_size: n, checksum: lowercase_hex_sha256}`, as `Lagrange.Checksum` names bytes.
  """
  @moduledoc tier: :internal
  defstruct []

  @type t :: %__MODULE__{}
  @type result :: %{byte_size: non_neg_integer(), checksum: String.t()}

  @spec new() :: t()
  def new, do: %__MODULE__{}

  defimpl Collectable do
    def into(_digest), do: {{:crypto.hash_init(:sha256), 0}, &collect/2}

    defp collect({hash, size}, {:cont, chunk}),
      do: {:crypto.hash_update(hash, chunk), size + IO.iodata_length(chunk)}

    defp collect({hash, size}, :done),
      do: %{
        byte_size: size,
        checksum: hash |> :crypto.hash_final() |> Base.encode16(case: :lower)
      }

    defp collect(_acc, :halt), do: :ok
  end
end
