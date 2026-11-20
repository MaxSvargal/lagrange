defmodule Lagrange.Resource.Secrets.Sealed do
  @moduledoc """
  A declared secret as it lives in memory: the stored ciphertext and the
  column it belongs to, never the plaintext (`platform/FR-281`).

  An action result, a changeset, a log line or a crash report can hold one
  and still hold no secret. `Lagrange.Resource.Secrets.Encrypted.open/1`
  turns it into the value; products call `Lagrange.Resource.Secrets.reveal/2`.
  """

  @enforce_keys [:ciphertext, :aad, :value]
  defstruct [:ciphertext, :aad, :value]

  @type t :: %__MODULE__{
          ciphertext: String.t(),
          aad: String.t(),
          value: :string | :map
        }

  defimpl Inspect do
    def inspect(_sealed, _opts), do: "#Lagrange.Resource.Secrets.Sealed<**redacted**>"
  end
end
