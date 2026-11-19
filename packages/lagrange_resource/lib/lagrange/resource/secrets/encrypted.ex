defmodule Lagrange.Resource.Secrets.Encrypted do
  @moduledoc """
  The type of a declared secret (`platform/FR-279`): AES-256-GCM under the
  platform key (`Lagrange.Resource.Secrets.Key`), a fresh 12-byte IV per
  write, stored as Base64 of `iv <> tag <> ciphertext` in a `text` column,
  the format of `AshSandbox.EncryptedSecret`.

  The additional authenticated data is the column's name,
  `"<resource>.<attribute>"`, so a ciphertext copied into another column
  does not open there.

  A value is sealed when it is cast, so it is a
  `Lagrange.Resource.Secrets.Sealed` from the changeset on: no action result
  holds the plaintext, and only `open/1` (behind
  `Lagrange.Resource.Secrets.reveal/2`) produces it.

  Products do not name this type; they declare `secrets do secret :name end`
  and the extension sets it with its constraints.

  ## Constraints

    * `value` - `:string` (default) or `:map`; a map is JSON-encoded first.
    * `aad` - the column's name, set by the `secrets` declaration.
  """

  use Ash.Type

  alias Lagrange.Resource.Secrets.{Error, Key, Sealed}

  @cipher :aes_256_gcm
  @iv_bytes 12
  @tag_bytes 16

  @constraints [
    value: [
      type: {:one_of, [:string, :map]},
      default: :string,
      doc: "What the secret holds: a string, or a map stored as JSON."
    ],
    aad: [
      type: :string,
      default: "",
      doc: "The column's name, `\"<resource>.<attribute>\"`."
    ]
  ]

  @impl true
  def constraints, do: @constraints

  @impl true
  def storage_type(_constraints), do: :text

  @impl true
  def cast_input(nil, _constraints), do: {:ok, nil}

  def cast_input(%Sealed{aad: aad} = sealed, constraints) do
    if aad == aad(constraints), do: {:ok, sealed}, else: :error
  end

  def cast_input(value, constraints) do
    with {:ok, plaintext} <- encode(value, value_type(constraints)) do
      {:ok, seal(plaintext, constraints)}
    end
  end

  @impl true
  def cast_stored(nil, _constraints), do: {:ok, nil}

  def cast_stored(stored, constraints) when is_binary(stored),
    do: {:ok, %Sealed{ciphertext: stored, aad: aad(constraints), value: value_type(constraints)}}

  def cast_stored(_stored, _constraints), do: :error

  @impl true
  def dump_to_native(nil, _constraints), do: {:ok, nil}
  def dump_to_native(%Sealed{ciphertext: stored}, _constraints), do: {:ok, stored}
  def dump_to_native(_value, _constraints), do: :error

  @impl true
  def equal?(%Sealed{ciphertext: left}, %Sealed{ciphertext: right}), do: left == right
  def equal?(left, right), do: left == right

  @impl true
  def cast_atomic(_expr, _constraints),
    do: {:not_atomic, "a secret is sealed in Elixir, not in an expression"}

  @doc false
  # Opens a sealed value under the current key, then the previous one, or
  # answers an `Error` naming the resource and attribute. Products call
  # `Lagrange.Resource.Secrets.reveal/2`, which records who asked.
  @spec open(Sealed.t()) :: {:ok, String.t() | map()} | {:error, Error.t()}
  def open(%Sealed{} = sealed), do: open_with(sealed, Key.readable())

  @doc false
  # The rotation opens under a chosen key list; nothing else should.
  @spec open_with(Sealed.t(), [binary()]) :: {:ok, String.t() | map()} | {:error, Error.t()}
  def open_with(%Sealed{ciphertext: stored, aad: aad, value: value}, keys) do
    with {:ok, iv, tag, ciphertext} <- split(stored),
         {:ok, plaintext} <- first_opening(keys, iv, tag, ciphertext, aad),
         {:ok, opened} <- decode(plaintext, value) do
      {:ok, opened}
    else
      {:error, reason} -> {:error, Error.for_aad(aad, reason)}
    end
  end

  @doc false
  # Seals `plaintext` for the column `constraints` name, under the current key.
  @spec seal(String.t(), keyword()) :: Sealed.t()
  def seal(plaintext, constraints) when is_binary(plaintext) do
    aad = aad(constraints)
    iv = :crypto.strong_rand_bytes(@iv_bytes)

    {ciphertext, tag} =
      :crypto.crypto_one_time_aead(@cipher, Key.current!(), iv, plaintext, aad, true)

    %Sealed{
      ciphertext: Base.encode64(iv <> tag <> ciphertext),
      aad: aad,
      value: value_type(constraints)
    }
  end

  @doc "Decodes and caches the configured keys now, so no later read has to."
  @spec warm() :: :ok
  defdelegate warm(), to: Key

  defp split(stored) do
    case Base.decode64(stored) do
      {:ok, <<iv::binary-size(@iv_bytes), tag::binary-size(@tag_bytes), ciphertext::binary>>} ->
        {:ok, iv, tag, ciphertext}

      _ ->
        {:error, :malformed}
    end
  end

  defp first_opening(keys, iv, tag, ciphertext, aad) do
    Enum.find_value(keys, {:error, :unreadable}, fn key ->
      case :crypto.crypto_one_time_aead(@cipher, key, iv, ciphertext, aad, tag, false) do
        plaintext when is_binary(plaintext) -> {:ok, plaintext}
        _ -> nil
      end
    end)
  end

  defp encode(value, :string) when is_binary(value), do: {:ok, value}

  defp encode(value, :map) when is_map(value) do
    case Jason.encode(value) do
      {:ok, json} -> {:ok, json}
      {:error, _} -> :error
    end
  end

  defp encode(_value, _type), do: :error

  defp decode(plaintext, :string), do: {:ok, plaintext}

  defp decode(plaintext, :map) do
    case Jason.decode(plaintext) do
      {:ok, map} when is_map(map) -> {:ok, map}
      _ -> {:error, :malformed}
    end
  end

  defp aad(constraints), do: Keyword.get(constraints, :aad, "")
  defp value_type(constraints), do: Keyword.get(constraints, :value, :string)
end
