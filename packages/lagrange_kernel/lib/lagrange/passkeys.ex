defmodule Lagrange.Passkeys do
  use Lagrange.Boundary,
    deps: [Lagrange.Platform.Config],
    dirty_xrefs: [Lagrange.Accounts.IdentityUrl]

  @moduledoc """
  WebAuthn ceremonies for both identities (`accounts/FR-030`, `operators/FR-014`):
  the relying party, the options a browser is handed, and the verification of
  what it answers. The only module that calls `Wax`.

  Responses are WebAuthn Level 3 JSON maps (`PublicKeyCredential.toJSON()`),
  binaries base64url-encoded without padding.
  """

  require Logger

  @type kind :: :studio | :admin
  @type relying_party :: %{id: String.t(), origin: String.t(), name: String.t()}
  @type ceremony :: :sign_in | :register | :step_up
  @type user_verification :: String.t()

  @timeout_ms 300_000
  @es256 -7

  @doc """
  The relying party of `kind`: the exact host and origin of the studio's
  `:identity_base_url` or the admin's `:admin_base_url`, read at call time. An unset
  `:admin_base_url` takes `admin.` on the identity host.
  """
  @spec relying_party(kind()) :: {:ok, relying_party()} | {:error, :unconfigured}
  def relying_party(:studio),
    do:
      from_url(
        Lagrange.Config.get_env(:lagrange_kernel, :identity_base_url),
        Lagrange.Platform.Config.product_name()
      )

  def relying_party(:admin),
    do:
      from_url(
        Lagrange.Config.get_env(:lagrange_kernel, :admin_base_url) ||
          Lagrange.Accounts.IdentityUrl.admin_default(),
        Lagrange.Platform.Config.product_name() <> " admin"
      )

  defp from_url(url, name) when is_binary(url) do
    case URI.parse(String.trim_trailing(url, "/")) do
      %URI{scheme: scheme, host: host} = uri
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        {:ok, %{id: host, origin: origin(uri), name: name}}

      _unusable ->
        unconfigured(name)
    end
  end

  defp from_url(_url, name), do: unconfigured(name)

  defp origin(%URI{scheme: scheme, host: host, port: port}) do
    if port in [nil, URI.default_port(scheme)],
      do: "#{scheme}://#{host}",
      else: "#{scheme}://#{host}:#{port}"
  end

  defp unconfigured(name) do
    key = {__MODULE__, :unconfigured_logged, name}

    unless :persistent_term.get(key, false) do
      :persistent_term.put(key, true)
      Logger.warning("passkeys are off for #{name}: its base URL is not configured")
    end

    {:error, :unconfigured}
  end

  @doc """
  The options JSON a browser passes to `PublicKeyCredential.parse*OptionsFromJSON`.

  Options: `:relying_party`, `:challenge` (raw bytes), `:user_verification`;
  for `:register` also `:user` (`%{id: uuid, name: String.t()}`) and `:exclude`
  (credential ids); for `:step_up`, `:allow` (credential ids).
  """
  @spec options(ceremony(), keyword()) :: map()
  def options(:register, opts) do
    rp = Keyword.fetch!(opts, :relying_party)
    user = Keyword.fetch!(opts, :user)

    %{
      "challenge" => encode(Keyword.fetch!(opts, :challenge)),
      "rp" => %{"id" => rp.id, "name" => rp.name},
      "user" => %{
        "id" => encode(user_handle(user.id)),
        "name" => to_string(user.name),
        "displayName" => to_string(user.name)
      },
      "pubKeyCredParams" => [
        %{"type" => "public-key", "alg" => @es256},
        %{"type" => "public-key", "alg" => -257}
      ],
      "timeout" => @timeout_ms,
      "attestation" => "none",
      "authenticatorSelection" => %{
        "residentKey" => "required",
        "requireResidentKey" => true,
        "userVerification" => Keyword.get(opts, :user_verification, "preferred")
      },
      "excludeCredentials" => descriptors(Keyword.get(opts, :exclude, []))
    }
  end

  def options(ceremony, opts) when ceremony in [:sign_in, :step_up] do
    rp = Keyword.fetch!(opts, :relying_party)

    %{
      "challenge" => encode(Keyword.fetch!(opts, :challenge)),
      "rpId" => rp.id,
      "timeout" => @timeout_ms,
      "userVerification" => Keyword.get(opts, :user_verification, "preferred"),
      "allowCredentials" => descriptors(Keyword.get(opts, :allow, []))
    }
  end

  defp descriptors(credential_ids),
    do: Enum.map(credential_ids, &%{"type" => "public-key", "id" => encode(&1)})

  @doc "The user handle of the account or operator `id`: its UUID as 16 bytes."
  @spec user_handle(Ecto.UUID.t()) :: binary()
  def user_handle(id), do: Ecto.UUID.dump!(id)

  @doc """
  Verifies a registration response against `challenge`. Options:
  `:relying_party`, `:user_verification`. Returns what the passkey row stores.
  """
  @spec verify_registration(map(), binary(), keyword()) ::
          {:ok,
           %{
             credential_id: binary(),
             public_key: binary(),
             sign_count: non_neg_integer(),
             aaguid: binary() | nil,
             transports: [String.t()],
             backed_up?: boolean()
           }}
          | {:error, term()}
  def verify_registration(response, challenge, opts) when is_binary(challenge) do
    with {:ok, inner} <- fetch_map(response, "response"),
         {:ok, client_data} <- fetch_bytes(inner, "clientDataJSON"),
         {:ok, attestation} <- fetch_bytes(inner, "attestationObject"),
         {:ok, {auth_data, _attestation}} <-
           Wax.register(attestation, client_data, wax_challenge(:register, challenge, opts)),
         %Wax.AttestedCredentialData{} = attested <- auth_data.attested_credential_data do
      {:ok,
       %{
         credential_id: attested.credential_id,
         public_key: CBOR.encode(attested.credential_public_key),
         sign_count: auth_data.sign_count,
         aaguid: attested.aaguid,
         transports: transports(inner),
         backed_up?: auth_data.flag_credential_backed_up == true
       }}
    else
      {:error, reason} -> {:error, reason}
      _malformed -> {:error, :malformed}
    end
  end

  def verify_registration(_response, _challenge, _opts), do: {:error, :malformed}

  defp transports(%{"transports" => transports}) when is_list(transports),
    do: Enum.filter(transports, &is_binary/1)

  defp transports(_inner), do: []

  @doc """
  Verifies an assertion against `challenge` and the stored passkey. Options:
  `:relying_party`, `:user_verification`, `:credential_id`, `:public_key` (the
  stored CBOR COSE key). Returns the presented signature counter.
  """
  @spec verify_assertion(map(), binary(), keyword()) ::
          {:ok, %{sign_count: non_neg_integer(), backed_up?: boolean()}} | {:error, term()}
  def verify_assertion(response, challenge, opts) when is_binary(challenge) do
    credential_id = Keyword.fetch!(opts, :credential_id)

    with {:ok, inner} <- fetch_map(response, "response"),
         {:ok, client_data} <- fetch_bytes(inner, "clientDataJSON"),
         {:ok, auth_data} <- fetch_bytes(inner, "authenticatorData"),
         {:ok, signature} <- fetch_bytes(inner, "signature"),
         {:ok, cose_key, ""} <- CBOR.decode(Keyword.fetch!(opts, :public_key)),
         {:ok, verified} <-
           Wax.authenticate(
             credential_id,
             auth_data,
             signature,
             client_data,
             wax_challenge(:sign_in, challenge, opts),
             [{credential_id, cose_key}]
           ) do
      {:ok,
       %{sign_count: verified.sign_count, backed_up?: verified.flag_credential_backed_up == true}}
    else
      {:error, reason} -> {:error, reason}
      _malformed -> {:error, :malformed}
    end
  end

  def verify_assertion(_response, _challenge, _opts), do: {:error, :malformed}

  @doc """
  Verifies `response` against a throwaway key, so a credential no row holds
  costs what a stored one does. Always an error.
  """
  @spec simulate_assertion(term(), binary(), keyword()) :: {:error, term()}
  def simulate_assertion(response, challenge, opts) do
    credential_id =
      case claimed(response) do
        {:ok, credential_id, _handle} -> credential_id
        :error -> <<0>>
      end

    response
    |> verify_assertion(
      challenge,
      Keyword.merge(opts, credential_id: credential_id, public_key: throwaway_key())
    )
    |> case do
      {:error, reason} -> {:error, reason}
      {:ok, _verified} -> {:error, :unknown_credential}
    end
  end

  defp throwaway_key do
    key = {__MODULE__, :throwaway_key}

    case :persistent_term.get(key, nil) do
      nil ->
        {<<4, x::binary-size(32), y::binary-size(32)>>, _private} =
          :crypto.generate_key(:ecdh, :secp256r1)

        cose = CBOR.encode(%{1 => 2, 3 => @es256, -1 => 1, -2 => x, -3 => y})
        :persistent_term.put(key, cose)
        cose

      cose ->
        cose
    end
  end

  @doc "The credential id and user handle an assertion names, decoded, or `:error`."
  @spec claimed(map()) :: {:ok, binary(), binary() | nil} | :error
  def claimed(%{"rawId" => raw_id} = response) when is_binary(raw_id) do
    handle =
      case get_in(response, ["response", "userHandle"]) do
        handle when is_binary(handle) and handle != "" -> decode(handle)
        _absent -> {:ok, nil}
      end

    with {:ok, credential_id} <- decode(raw_id),
         {:ok, handle} <- handle do
      {:ok, credential_id, handle}
    end
  end

  def claimed(_response), do: :error

  defp wax_challenge(:register, bytes, opts) do
    rp = Keyword.fetch!(opts, :relying_party)

    Wax.new_registration_challenge(
      bytes: bytes,
      origin: rp.origin,
      rp_id: rp.id,
      attestation: "none",
      user_verification: Keyword.get(opts, :user_verification, "preferred"),
      trusted_attestation_types: [:none, :self, :basic, :uncertain, :attca, :anonca],
      verify_trust_root: false,
      timeout: div(@timeout_ms, 1000)
    )
  end

  defp wax_challenge(:sign_in, bytes, opts) do
    rp = Keyword.fetch!(opts, :relying_party)

    Wax.new_authentication_challenge(
      bytes: bytes,
      origin: rp.origin,
      rp_id: rp.id,
      user_verification: Keyword.get(opts, :user_verification, "preferred"),
      timeout: div(@timeout_ms, 1000)
    )
  end

  defp fetch_map(map, key) when is_map(map) do
    case Map.fetch(map, key) do
      {:ok, %{} = value} -> {:ok, value}
      _missing -> {:error, :malformed}
    end
  end

  defp fetch_map(_map, _key), do: {:error, :malformed}

  defp fetch_bytes(map, key) do
    case Map.fetch(map, key) do
      {:ok, value} when is_binary(value) -> decode(value)
      _missing -> {:error, :malformed}
    end
  end

  @doc "Base64url without padding, as WebAuthn JSON carries bytes."
  @spec encode(binary()) :: String.t()
  def encode(bytes), do: Base.url_encode64(bytes, padding: false)

  defp decode(text) do
    case text |> String.trim_trailing("=") |> Base.url_decode64(padding: false) do
      {:ok, bytes} -> {:ok, bytes}
      :error -> {:error, :malformed}
    end
  end
end
