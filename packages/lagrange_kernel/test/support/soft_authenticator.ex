defmodule Lagrange.Test.SoftAuthenticator do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  A software WebAuthn authenticator for graders. It holds one ES256
  credential and answers registration and authentication ceremonies with
  WebAuthn Level 3 JSON maps, whose byte fields are base64url without padding.

  Every ceremony option can be forged: `:origin`, `:rp_id`, `:uv`, `:up`,
  `:sign_count`, `:challenge` (the bytes written into `clientDataJSON`, in
  place of the ones answered) and `:user_handle` (`nil` leaves it out).
  `:origin` defaults to the configured studio URL, and `:rp_id` to its host.
  """

  import Bitwise, only: [|||: 2]

  defstruct [:credential_id, :user_handle, :private_key, :public_key, :cose_key, :aaguid]

  @type t :: %__MODULE__{
          credential_id: binary(),
          user_handle: binary() | nil,
          private_key: binary(),
          public_key: binary(),
          cose_key: %{integer() => integer() | binary()},
          aaguid: binary()
        }

  @flag_up 0x01
  @flag_uv 0x04
  @flag_be 0x08
  @flag_bs 0x10
  @flag_at 0x40

  @doc """
  A new credential. Options: `:user_handle` (16 raw bytes, or the owner's
  UUID string), `:credential_id` (raw bytes), `:aaguid` (16 bytes).
  """
  @spec new(keyword()) :: t()
  def new(opts \\ []) do
    {public, private} = :crypto.generate_key(:ecdh, :secp256r1)
    <<4, x::binary-size(32), y::binary-size(32)>> = public

    %__MODULE__{
      credential_id:
        Keyword.get_lazy(opts, :credential_id, fn -> :crypto.strong_rand_bytes(32) end),
      user_handle: handle(Keyword.get(opts, :user_handle)),
      private_key: private,
      public_key: public,
      cose_key: %{1 => 2, 3 => -7, -1 => 1, -2 => x, -3 => y},
      aaguid: Keyword.get(opts, :aaguid, <<0::128>>)
    }
  end

  @doc "The 16 raw bytes WebAuthn carries as the user handle of `uuid`."
  @spec user_handle(String.t() | binary() | nil) :: binary() | nil
  def user_handle(uuid), do: handle(uuid)

  @doc "A registration response (`navigator.credentials.create` then `toJSON()`)."
  @spec attestation(t(), binary(), keyword()) :: map()
  def attestation(%__MODULE__{} = authenticator, challenge_bytes, opts \\ []) do
    {origin, rp_id} = origin_and_rp_id(opts)

    client_data =
      client_data("webauthn.create", Keyword.get(opts, :challenge, challenge_bytes), origin)

    attested =
      authenticator.aaguid <>
        <<byte_size(authenticator.credential_id)::16>> <>
        authenticator.credential_id <> CBOR.encode(authenticator.cose_key)

    auth_data = authenticator_data(rp_id, opts, @flag_at) <> attested

    attestation_object =
      CBOR.encode(%{
        "fmt" => "none",
        "attStmt" => %{},
        "authData" => %CBOR.Tag{tag: :bytes, value: auth_data}
      })

    %{
      "id" => b64(authenticator.credential_id),
      "rawId" => b64(authenticator.credential_id),
      "type" => "public-key",
      "authenticatorAttachment" => "platform",
      "clientExtensionResults" => %{},
      "response" => %{
        "clientDataJSON" => b64(client_data),
        "attestationObject" => b64(attestation_object),
        "authenticatorData" => b64(auth_data),
        "publicKey" => b64(spki(authenticator.public_key)),
        "publicKeyAlgorithm" => -7,
        "transports" => ["internal", "hybrid"]
      }
    }
  end

  @doc "An authentication response (`navigator.credentials.get` then `toJSON()`)."
  @spec assertion(t(), binary(), keyword()) :: map()
  def assertion(%__MODULE__{} = authenticator, challenge_bytes, opts \\ []) do
    {origin, rp_id} = origin_and_rp_id(opts)

    client_data =
      client_data("webauthn.get", Keyword.get(opts, :challenge, challenge_bytes), origin)

    auth_data = authenticator_data(rp_id, opts, 0)

    signature =
      :crypto.sign(
        :ecdsa,
        :sha256,
        auth_data <> :crypto.hash(:sha256, client_data),
        [authenticator.private_key, :secp256r1]
      )

    user_handle =
      if Keyword.has_key?(opts, :user_handle),
        do: handle(opts[:user_handle]),
        else: authenticator.user_handle

    response =
      %{
        "clientDataJSON" => b64(client_data),
        "authenticatorData" => b64(auth_data),
        "signature" => b64(signature)
      }
      |> then(fn r -> if user_handle, do: Map.put(r, "userHandle", b64(user_handle)), else: r end)

    %{
      "id" => b64(authenticator.credential_id),
      "rawId" => b64(authenticator.credential_id),
      "type" => "public-key",
      "authenticatorAttachment" => "platform",
      "clientExtensionResults" => %{},
      "response" => response
    }
  end

  @doc "Base64url without padding, as WebAuthn JSON carries bytes."
  @spec b64(binary()) :: String.t()
  def b64(bytes), do: Base.url_encode64(bytes, padding: false)

  @doc "The bytes of a base64url field, padded or not."
  @spec unb64(String.t()) :: binary()
  def unb64(text), do: Base.url_decode64!(text, padding: false)

  defp origin_and_rp_id(opts) do
    origin = Keyword.get_lazy(opts, :origin, &studio_origin/0)
    {origin, Keyword.get_lazy(opts, :rp_id, fn -> URI.parse(origin).host end)}
  end

  defp studio_origin do
    uri = URI.parse(Lagrange.Config.fetch_env!(:lagrange_platform, :identity_base_url))
    %URI{scheme: uri.scheme, host: uri.host, port: uri.port} |> URI.to_string()
  end

  defp client_data(type, challenge, origin) do
    Jason.encode!(%{
      "type" => type,
      "challenge" => b64(challenge),
      "origin" => origin,
      "crossOrigin" => false
    })
  end

  defp authenticator_data(rp_id, opts, extra_flags) do
    flags =
      Enum.reduce(
        [
          {Keyword.get(opts, :up, true), @flag_up},
          {Keyword.get(opts, :uv, true), @flag_uv},
          {Keyword.get(opts, :backed_up, false), @flag_be ||| @flag_bs}
        ],
        extra_flags,
        fn
          {true, bit}, acc -> acc ||| bit
          {_off, _bit}, acc -> acc
        end
      )

    :crypto.hash(:sha256, rp_id) <> <<flags::8, Keyword.get(opts, :sign_count, 0)::32>>
  end

  @p256_spki_prefix Base.decode16!("3059301306072A8648CE3D020106082A8648CE3D030107034200")

  defp spki(<<4, _::binary-size(64)>> = public_key), do: @p256_spki_prefix <> public_key

  defp handle(nil), do: nil
  defp handle(<<_::binary-size(16)>> = raw), do: raw
  defp handle(uuid) when is_binary(uuid), do: Ecto.UUID.dump!(uuid)
end
