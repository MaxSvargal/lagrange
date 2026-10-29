defmodule Lagrange.Passkeys.Preparations.VerifyPasskey do
  @moduledoc """
  The passkey sign-in check: spends the `:sign_in`
  challenge, requires it to be the one bound to the browser's session, finds
  the passkey by credential id, requires the user handle to name its owner and
  verifies the assertion. The read then finds only that owner, and a found
  owner has the use recorded and a token generated.

  Option `:strategy`, the strategy name. Option `:on_regression`, a module
  whose `passkey_regressed/1` is told of a passkey whose signature counter
  went backwards. Every refusal is one
  `AuthenticationFailed`; an unknown credential is verified against a throwaway
  key so it takes the same path.
  """
  use Ash.Resource.Preparation

  require Ash.Query
  require Logger

  alias AshAuthentication.Errors.AuthenticationFailed
  alias AshAuthentication.{Info, Jwt}
  alias Lagrange.Passkeys.Strategy

  @impl true
  def prepare(query, opts, context) do
    strategy = Info.strategy!(query.resource, opts[:strategy] || :passkey)

    query
    |> Ash.Query.before_action(&verify(&1, strategy))
    |> Ash.Query.after_action(&admit(&1, &2, strategy, opts[:on_regression], context))
  end

  defp verify(query, strategy) do
    case check(query, strategy) do
      {:ok, passkey, verified} ->
        owner_id = owner_of(passkey, strategy)

        query
        |> Ash.Query.filter(id == ^owner_id)
        |> Ash.Query.set_context(%{
          passkey_verified: {passkey, verified},
          passkey_owner: owner_id
        })

      {:error, reason, passkey} ->
        query
        |> Ash.Query.filter(false)
        |> Ash.Query.set_context(%{
          passkey_refused: reason,
          passkey_owner: if(names_owner?(reason), do: owner_of(passkey, strategy))
        })
    end
  end

  defp names_owner?(reason),
    do: reason not in [:malformed, :not_this_session, :challenge, :user_handle]

  defp owner_of(nil, _strategy), do: nil
  defp owner_of(passkey, strategy), do: Map.fetch!(passkey, Strategy.owner_field(strategy))

  defp check(query, strategy) do
    response = Ash.Query.get_argument(query, :response)

    case Lagrange.Passkeys.claimed(response) do
      {:ok, credential_id, handle} ->
        passkey = find(strategy, credential_id)

        case verify_claim(query, strategy, passkey, handle, response) do
          {:ok, verified} -> {:ok, passkey, verified}
          {:error, reason} -> {:error, reason, passkey}
        end

      _malformed ->
        {:error, :malformed, nil}
    end
  end

  defp verify_claim(query, strategy, passkey, handle, response) do
    challenge_id = Ash.Query.get_argument(query, :challenge_id)

    with :ok <- bound_to_session(query.context, challenge_id),
         {:ok, challenge} <-
           tagged(
             Lagrange.Passkeys.Challenges.spend(
               strategy.challenge_resource,
               challenge_id,
               :sign_in,
               {
                 challenge_owner(strategy),
                 nil
               }
             ),
             :challenge
           ),
         {:ok, rp} <- Lagrange.Passkeys.relying_party(strategy.relying_party),
         {:ok, passkey} <- known(passkey, response, challenge.challenge, rp),
         :ok <- handle_names_owner(handle, owner_of(passkey, strategy)) do
      Lagrange.Passkeys.verify_assertion(response, challenge.challenge,
        relying_party: rp,
        user_verification: Strategy.user_verification(strategy),
        credential_id: passkey.credential_id,
        public_key: passkey.public_key
      )
    end
  end

  defp challenge_owner(strategy) do
    strategy.challenge_resource
    |> Ash.Resource.Info.attributes()
    |> Enum.find(&(&1.name in [:user_id, :operator_id]))
    |> Map.fetch!(:name)
  end

  defp bound_to_session(context, challenge_id) do
    with {:ok, id} <- Ecto.UUID.cast(challenge_id),
         true <- id in List.wrap(context[:passkey_session_challenge]) do
      :ok
    else
      _unbound -> {:error, :not_this_session}
    end
  end

  defp find(strategy, credential_id) do
    case strategy.passkey_resource
         |> Ash.Query.filter(credential_id == ^credential_id)
         |> Ash.read_one(authorize?: false) do
      {:ok, %{} = passkey} -> passkey
      _unknown -> nil
    end
  end

  defp known(nil, response, challenge, rp) do
    Lagrange.Passkeys.simulate_assertion(response, challenge, relying_party: rp)
    {:error, :unknown_credential}
  end

  defp known(passkey, _response, _challenge, _rp), do: {:ok, passkey}

  defp handle_names_owner(handle, owner_id) do
    if handle == Lagrange.Passkeys.user_handle(owner_id), do: :ok, else: {:error, :user_handle}
  end

  defp tagged(:error, reason), do: {:error, reason}
  defp tagged(ok, _reason), do: ok

  defp admit(query, [record], strategy, on_regression, context) do
    case query.context do
      %{passkey_verified: {passkey, verified}} ->
        record_use(strategy, passkey, verified, on_regression)
        token_type = query.context[:token_type] || :user
        {:ok, [with_token(token_type, record, Ash.Context.to_opts(context))]}

      _unverified ->
        {:error, refused(query, strategy, :unverified)}
    end
  end

  defp admit(query, _none, strategy, _on_regression, _context) do
    {:error, refused(query, strategy, Map.get(query.context, :passkey_refused, :no_account))}
  end

  defp record_use(strategy, passkey, verified, on_regression) do
    if passkey.sign_count > 0 and verified.sign_count > 0 and
         verified.sign_count <= passkey.sign_count do
      :telemetry.execute(
        [:lagrange, :passkeys, :counter_regressed],
        %{stored: passkey.sign_count, presented: verified.sign_count},
        %{passkey_id: passkey.id, resource: strategy.passkey_resource}
      )

      if on_regression, do: on_regression.passkey_regressed(passkey)
    end

    passkey
    |> Ash.Changeset.for_update(:record_use, %{
      sign_count: max(passkey.sign_count, verified.sign_count),
      backed_up?: verified.backed_up?
    })
    |> Ash.update(authorize?: false)
    |> case do
      {:ok, _passkey} ->
        :ok

      {:error, error} ->
        Logger.warning("could not record a passkey use: #{Exception.message(error)}")
    end
  end

  defp with_token(purpose, record, opts) do
    if Info.authentication_tokens_enabled?(record.__struct__) do
      {:ok, token, _claims} = Jwt.token_for_user(record, %{"purpose" => to_string(purpose)}, opts)
      Ash.Resource.put_metadata(record, :token, token)
    else
      record
    end
  end

  defp refused(query, strategy, reason) do
    AuthenticationFailed.exception(
      strategy: strategy,
      query: query,
      caused_by: %{
        module: __MODULE__,
        strategy: strategy,
        action: :sign_in,
        message: inspect(reason)
      }
    )
  end
end
