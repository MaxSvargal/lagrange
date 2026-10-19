defmodule Axonn.Promoted.SignInWithPasskeys.Passkeys do
  @moduledoc """
  Ceremony fixtures for the passkey graders, through the product's own
  interfaces: `Axonn.Passkeys.relying_party/1`, each
  domain's `PasskeyChallenge.issue`, the `Passkey` actions and the
  `sign_in_with_passkey` reads. Credentials come from
  `Axonn.Test.SoftAuthenticator`.

  Modules the change adds are only ever called at run time, so a grader that
  requires this file compiles before they exist and fails on the missing
  module.
  """

  import ExUnit.Assertions

  alias Axonn.Test.SoftAuthenticator, as: Soft

  @customer %{
    challenge: Axonn.Accounts.PasskeyChallenge,
    passkey: Axonn.Accounts.Passkey,
    identity: Axonn.Accounts.User,
    owner: :user_id,
    rp: :studio
  }

  @operator %{
    challenge: Axonn.Operators.PasskeyChallenge,
    passkey: Axonn.Operators.Passkey,
    identity: Axonn.Operators.Operator,
    owner: :operator_id,
    rp: :admin
  }

  def side(:customer), do: @customer
  def side(:operator), do: @operator

  @doc "The configured relying party of `kind` (`:studio` or `:admin`)."
  def rp!(kind) do
    assert {:ok, %{id: _id, origin: _origin} = rp} = Axonn.Passkeys.relying_party(kind)
    rp
  end

  @doc "A challenge row issued for `ceremony` and, when given, its owner."
  def issue!(side, ceremony, owner_id \\ nil) do
    %{challenge: resource, owner: owner} = side(side)

    attrs =
      if owner_id, do: %{:ceremony => ceremony, owner => owner_id}, else: %{ceremony: ceremony}

    resource
    |> Ash.Changeset.for_create(:issue, attrs, authorize?: false)
    |> Ash.create!(authorize?: false)
  end

  @doc "A SoftAuthenticator credential whose user handle is `owner_id`."
  def authenticator(owner_id, opts \\ []), do: Soft.new(Keyword.put(opts, :user_handle, owner_id))

  @doc "A registration response for `challenge` from the relying party of `side`."
  def attestation(side, soft, challenge_bytes, opts \\ []) do
    Soft.attestation(soft, challenge_bytes, ceremony_opts(side, opts))
  end

  @doc "An authentication response for `challenge` from the relying party of `side`."
  def assertion(side, soft, challenge_bytes, opts \\ []) do
    Soft.assertion(soft, challenge_bytes, ceremony_opts(side, opts))
  end

  defp ceremony_opts(side, opts) do
    rp = rp!(side(side).rp)

    opts
    |> Keyword.put_new(:origin, rp.origin)
    |> Keyword.put_new(:rp_id, rp.id)
  end

  @doc "Runs `register` for `actor` with a fresh `:register` challenge; returns the result."
  def register(side, actor, soft, opts \\ []) do
    %{passkey: resource} = side(side)
    challenge = issue!(side, :register, actor.id)
    response = attestation(side, soft, challenge.challenge, opts)

    resource
    |> Ash.Changeset.for_create(:register, %{challenge_id: challenge.id, response: response},
      actor: actor
    )
    |> Ash.create()
  end

  @doc "A registered passkey for `actor`, with the SoftAuthenticator that holds its key."
  def registered!(side, actor, opts \\ []) do
    soft = authenticator(actor.id, Keyword.take(opts, [:credential_id]))
    assert {:ok, passkey} = register(side, actor, soft, Keyword.drop(opts, [:credential_id]))
    {passkey, soft}
  end

  @doc "`mine` for `actor`."
  def mine(side, actor) do
    side(side).passkey
    |> Ash.Query.for_read(:mine, %{}, actor: actor)
    |> Ash.read!()
  end

  @doc "Every passkey row of `side`, read past policy, as the database holds it."
  def stored(side) do
    side(side).passkey
    |> Ash.read!(authorize?: false)
  end

  @doc "The stored row for `id`, past policy, or nil."
  def stored(side, id) do
    Enum.find(stored(side), &(&1.id == id))
  end

  @doc "Runs the identity's `sign_in_with_passkey` read, as ash_authentication does."
  def sign_in(side, challenge_id, response) do
    side(side).identity
    |> Ash.Query.new()
    |> Ash.Query.set_context(%{
      private: %{ash_authentication?: true},
      passkey_session_challenge: [challenge_id]
    })
    |> Ash.Query.for_read(:sign_in_with_passkey, %{challenge_id: challenge_id, response: response})
    |> Ash.read_one()
  end

  @doc "Issues a `:sign_in` challenge, answers it with `soft`, and signs in."
  def sign_in_with(side, soft, opts \\ []) do
    challenge = issue!(side, :sign_in)
    sign_in(side, challenge.id, assertion(side, soft, challenge.challenge, opts))
  end

  @doc "True when a sign-in result admitted `subject` with a token."
  def admitted?(result, subject) do
    case result do
      {:ok, %{id: id, __metadata__: %{token: token}}} when is_binary(token) -> id == subject.id
      _other -> false
    end
  end

  @doc "True when `error` is, or wraps, `AshAuthentication.Errors.AuthenticationFailed`."
  def authentication_failed?(%AshAuthentication.Errors.AuthenticationFailed{}), do: true

  def authentication_failed?(%{errors: errors}) when is_list(errors),
    do: Enum.any?(errors, &authentication_failed?/1)

  def authentication_failed?(_other), do: false

  @doc "The refusal a sign-in result carries, asserting it is an authentication failure."
  def refusal!(result) do
    assert {:error, error} = result
    assert authentication_failed?(error), "expected AuthenticationFailed, got: #{inspect(error)}"
    error
  end

  @doc "Moves a challenge's expiry into the past, as five minutes would."
  def expire!(side, challenge_id) do
    table = AshPostgres.DataLayer.Info.table(side(side).challenge)

    Axonn.Platform.TestRepo.query!(
      "UPDATE #{table} SET expires_at = now() - interval '1 second' WHERE id = $1",
      [Ecto.UUID.dump!(challenge_id)]
    )
  end

  @doc "Puts `key` in the `:axonn` env for the rest of the test."
  def put_axonn_env(key, value) do
    previous = Application.fetch_env(:axonn, key)
    Application.put_env(:axonn, key, value)

    ExUnit.Callbacks.on_exit(fn ->
      case previous do
        {:ok, value} -> Application.put_env(:axonn, key, value)
        :error -> Application.delete_env(:axonn, key)
      end
    end)
  end

  @doc "The base64url field of a JSON options map, as bytes."
  def bytes(b64) when is_binary(b64), do: Soft.unb64(b64)

  @p256_pkcs8_prefix Base.decode16!(
                       "3041020100301306072A8648CE3D020106082A8648CE3D030107042730250201010420"
                     )

  @doc "The SoftAuthenticator's key as the PKCS#8 DER Chromium's virtual authenticator imports."
  def pkcs8(%Soft{private_key: <<_::binary-size(32)>> = key}), do: @p256_pkcs8_prefix <> key
end
