defmodule Lagrange.Operators do
  @moduledoc """
  Platform staff: the people who sign in to the admin app.

  An operator is not an `Lagrange.Accounts.User`. The two share no resource, no
  token store and no strategy, so no customer reset, magic link or session
  reaches an operator.
  """
  @moduledoc tier: :public
  use Lagrange.Domain,
    ash: [otp_app: :lagrange_kernel],
    boundary: [check: [in: false, out: false]]

  require Ash.Query

  alias Lagrange.Operators.Operator

  @doc "PubSub topic every live admin socket of one operator subscribes to."
  @spec socket_topic(Ash.UUID.t()) :: String.t()
  def socket_topic(operator_id), do: "operator_socket:" <> to_string(operator_id)

  @doc """
  The Ash options every admin call makes as `operator`: the operator as actor,
  and the house tenant as tenant and scope. Work
  started with them is admitted and metered as the platform's own. A screen
  that acts on a customer's record replaces the tenant and passes the reason
  the operator typed as `context.operator_reason`.
  """
  @spec scope(Operator.t()) :: Keyword.t()
  def scope(%Operator{house_tenant_id: house_tenant_id} = operator) do
    # `owner_ref` is the calculation's value, set here rather than loaded: it
    # is the house tenant id as a string, and the sandbox owner check reads it.
    actor = %{operator | owner_ref: to_string(house_tenant_id)}
    [actor: actor, tenant: house_tenant_id, context: %{tenant_id: house_tenant_id}]
  end

  @doc """
  Mints an operator's single-use enrollment token: a stored JWT with purpose
  `enrollment` and a 24-hour lifetime. `:enroll` spends it.
  """
  @spec enrollment_token(Operator.t()) :: {:ok, String.t()} | :error
  def enrollment_token(%Operator{} = operator) do
    case AshAuthentication.Jwt.token_for_user(
           operator,
           %{"act" => "enroll"},
           purpose: :enrollment,
           token_lifetime: {24, :hours}
         ) do
      {:ok, token, _claims} -> {:ok, token}
      :error -> :error
    end
  end

  @doc """
  Issues a `:register` challenge for `operator` and the creation options the
  admin's browser is handed, as `%{"challengeId", "publicKey"}`.
  """
  @spec passkey_registration(Operator.t(), [binary()]) :: {:ok, map()} | {:error, term()}
  def passkey_registration(%Operator{} = operator, exclude \\ []) do
    with {:ok, rp} <- Lagrange.Passkeys.relying_party(:admin),
         {:ok, challenge} <-
           Lagrange.Passkeys.Challenges.issue(
             Lagrange.Operators.PasskeyChallenge,
             :register,
             {:operator_id, operator.id}
           ) do
      {:ok,
       %{
         "challengeId" => challenge.id,
         "publicKey" =>
           Lagrange.Passkeys.options(:register,
             relying_party: rp,
             challenge: challenge.challenge,
             user: %{id: operator.id, name: operator.email},
             user_verification: "required",
             exclude: exclude
           )
       }}
    end
  end

  @doc """
  Issues a `:step_up` challenge for `operator` and the request options the
  step-up prompt hands the browser, as `%{"challengeId", "publicKey"}`.
  """
  @spec passkey_step_up_options(Operator.t()) :: {:ok, map()} | {:error, term()}
  def passkey_step_up_options(%Operator{} = operator) do
    with {:ok, rp} <- Lagrange.Passkeys.relying_party(:admin),
         {:ok, passkeys} <- my_operator_passkeys(actor: operator),
         {:ok, challenge} <-
           Lagrange.Passkeys.Challenges.issue(
             Lagrange.Operators.PasskeyChallenge,
             :step_up,
             {:operator_id, operator.id}
           ) do
      {:ok,
       %{
         "challengeId" => challenge.id,
         "publicKey" =>
           Lagrange.Passkeys.options(:step_up,
             relying_party: rp,
             challenge: challenge.challenge,
             user_verification: "required",
             allow: Enum.map(passkeys, & &1.credential_id)
           )
       }}
    end
  end

  @doc "True when `operator` holds a passkey."
  @spec has_passkey?(Operator.t()) :: boolean()
  def has_passkey?(%Operator{} = operator) do
    Lagrange.Operators.Passkey
    |> Ash.Query.filter(operator_id == ^operator.id)
    |> Ash.exists?(authorize?: false)
  end

  @doc """
  Confirms a current TOTP code for a signed-in operator. Returns the operator
  with `stepped_up_at` in its metadata, which `Checks.RecentSecondFactor`
  reads; the admin keeps that time in the session. A code is spent here as at
  sign-in, so it cannot be used twice.

  A wrong code counts toward the sign-in lock, and a locked operator is
  refused whatever the code: each counted failure is audited as
  `step_up_failed`, and `{:error, :locked}` says to wait.
  """
  @spec confirm_second_factor(
          Operator.t(),
          String.t() | {:passkey, Ecto.UUID.t(), map()} | nil
        ) ::
          {:ok, Operator.t()} | {:error, :invalid_code | :locked}
  def confirm_second_factor(
        %Operator{disabled_at: nil} = operator,
        {:passkey, challenge_id, response}
      ) do
    with :ok <- unlocked(operator),
         {:ok, verified, passkey} <- passkey_step_up(operator, challenge_id, response) do
      record_passkey_use(passkey, verified)
      {:ok, Ash.Resource.put_metadata(operator, :stepped_up_at, DateTime.utc_now())}
    else
      :locked -> {:error, :locked}
      _refused -> refuse_step_up(operator)
    end
  end

  def confirm_second_factor(%Operator{disabled_at: nil} = operator, code)
      when not is_tuple(code) do
    case Lagrange.Operators.SecondFactor.accept(operator, code) do
      {:ok, operator} ->
        {:ok, Ash.Resource.put_metadata(operator, :stepped_up_at, DateTime.utc_now())}

      :error ->
        refuse_step_up(operator)
    end
  end

  def confirm_second_factor(_operator, _code), do: {:error, :invalid_code}

  defp unlocked(operator) do
    Operator
    |> Ash.Query.filter(id == ^operator.id and not is_nil(locked_until) and locked_until > now())
    |> Ash.exists?(authorize?: false)
    |> if(do: :locked, else: :ok)
  end

  defp passkey_step_up(operator, challenge_id, response) do
    with {:ok, challenge} <-
           Lagrange.Passkeys.Challenges.spend(
             Lagrange.Operators.PasskeyChallenge,
             challenge_id,
             :step_up,
             {:operator_id, operator.id}
           ),
         {:ok, rp} <- Lagrange.Passkeys.relying_party(:admin),
         {:ok, credential_id, _handle} <- Lagrange.Passkeys.claimed(response),
         {:ok, passkey} <- own_passkey(operator, credential_id, response, challenge, rp),
         {:ok, verified} <-
           Lagrange.Passkeys.verify_assertion(response, challenge.challenge,
             relying_party: rp,
             user_verification: "required",
             credential_id: passkey.credential_id,
             public_key: passkey.public_key
           ) do
      {:ok, verified, passkey}
    end
  end

  defp own_passkey(operator, credential_id, response, challenge, rp) do
    Lagrange.Operators.Passkey
    |> Ash.Query.filter(operator_id == ^operator.id and credential_id == ^credential_id)
    |> Ash.read_one(authorize?: false)
    |> case do
      {:ok, %{} = passkey} ->
        {:ok, passkey}

      _unknown ->
        Lagrange.Passkeys.simulate_assertion(response, challenge.challenge, relying_party: rp)
    end
  end

  defp record_passkey_use(passkey, verified) do
    if passkey.sign_count > 0 and verified.sign_count > 0 and
         verified.sign_count <= passkey.sign_count do
      Lagrange.Operators.OwnActs.record(passkey.operator_id, "passkey_counter_regressed", %{
        sign_in_method: :passkey
      })
    end

    passkey
    |> Ash.Changeset.for_update(:record_use, %{
      sign_count: Kernel.max(passkey.sign_count, verified.sign_count),
      backed_up?: verified.backed_up?
    })
    |> Ash.update(authorize?: false)
  end

  defp refuse_step_up(operator) do
    case Lagrange.Operators.Lockout.register_failure(operator.id) do
      :already_locked ->
        {:error, :locked}

      counted ->
        Lagrange.Operators.OwnActs.record(operator.id, "step_up_failed")
        if counted == :locked, do: {:error, :locked}, else: {:error, :invalid_code}
    end
  end

  @doc """
  The operator's studio account, made now when it has none, as the backfill
  would make it, and a member of the house tenant (`operators/FR-016`). An
  account whose membership was put back carries `restored?: true` in its
  metadata.
  """
  @spec studio_account(Operator.t()) :: {:ok, Lagrange.Accounts.User.t()} | {:error, term()}
  def studio_account(%Operator{id: id, house_tenant_id: house_tenant_id}) do
    case Lagrange.Accounts.operator_account(id, authorize?: false, not_found_error?: false) do
      {:ok, nil} ->
        Lagrange.Accounts.provision_operator_account(id, house_tenant_id, authorize?: false)

      {:ok, account} ->
        keep_house_membership(account, house_tenant_id)

      other ->
        other
    end
  end

  defp keep_house_membership(account, house_tenant_id) do
    case Lagrange.Accounts.membership_for(account.id, house_tenant_id,
           authorize?: false,
           not_found_error?: false
         ) do
      {:ok, nil} ->
        case Lagrange.Accounts.grant_membership(account.id, house_tenant_id, authorize?: false) do
          {:ok, _membership} -> {:ok, Ash.Resource.put_metadata(account, :restored?, true)}
          {:error, error} -> {:error, error}
        end

      {:ok, _membership} ->
        {:ok, account}

      {:error, error} ->
        {:error, error}
    end
  end

  @handoff_purpose "operator_handoff"

  @doc """
  A handoff to the studio for `template_id`: a
  studio-origin `/operator-handoff/<token>` address. The token is a stored
  JWT of the operator's studio account with purpose `operator_handoff` and
  the template in a claim, living 60 seconds and spent by
  `consume_studio_handoff/1`. Minting it writes a `studio_handoff` audit
  entry naming the operator and the template.

  The token is stored under its own purpose, never `user`, so it cannot
  serve as a session token.
  """
  @spec studio_handoff(Operator.t(), Ash.UUID.t()) :: {:ok, String.t()} | {:error, term()}
  def studio_handoff(%Operator{disabled_at: nil} = operator, template_id)
      when is_binary(template_id) do
    with {:ok, account} <- studio_account(operator),
         {:ok, token, _claims} <-
           AshAuthentication.Jwt.token_for_user(
             account,
             %{"purpose" => @handoff_purpose, "template_id" => template_id},
             purpose: :operator_handoff,
             token_lifetime: {60, :seconds}
           ),
         {:ok, _entry} <-
           record_audit_event(
             %{
               operator_id: operator.id,
               action: "studio_handoff",
               target_type: "template",
               target_id: template_id,
               metadata: %{}
             },
             authorize?: false
           ) do
      {:ok, Lagrange.Accounts.IdentityUrl.absolute("/operator-handoff/" <> token)}
    else
      :error -> {:error, :token_not_minted}
      {:error, error} -> {:error, error}
    end
  end

  def studio_handoff(%Operator{}, _template_id), do: {:error, :operator_disabled}

  @doc """
  Spends a handoff token. Accepted only when it is
  signed, unexpired, unspent, of purpose `operator_handoff`, and its studio
  account's operator is enabled. The token is revoked first, conditionally,
  so of two requests racing on one link at most one is let in.

  Returns the account carrying a fresh session token in its `:token`
  metadata, ready for the studio's session, its operator and the template.
  Every refusal is the same `{:error, :refused}`.
  """
  @spec consume_studio_handoff(String.t()) ::
          {:ok,
           %{
             account: Lagrange.Accounts.User.t(),
             operator: Operator.t(),
             template_id: Ash.UUID.t()
           }}
          | {:error, :refused}
  def consume_studio_handoff(token) when is_binary(token) do
    alias AshAuthentication.{Jwt, TokenResource}

    with {:ok, %{"purpose" => @handoff_purpose, "template_id" => template_id, "sub" => sub},
          resource} <- Jwt.verify(token, Lagrange.Accounts.User),
         :ok <-
           TokenResource.Actions.revoke(Lagrange.Accounts.Token, token,
             single_use?: true,
             authorize?: false
           ),
         {:ok, %{operator_id: operator_id} = account} when is_binary(operator_id) <-
           AshAuthentication.subject_to_user(sub, resource, authorize?: false),
         {:ok, %Operator{disabled_at: nil} = operator} <-
           get_operator(operator_id, authorize?: false),
         {:ok, session_token, _claims} <- Jwt.token_for_user(account) do
      {:ok,
       %{
         account: Ash.Resource.put_metadata(account, :token, session_token),
         operator: operator,
         template_id: template_id
       }}
    else
      _refused -> {:error, :refused}
    end
  end

  def consume_studio_handoff(_token), do: {:error, :refused}

  resources do
    resource Lagrange.Operators.PasskeyChallenge

    resource Lagrange.Operators.Passkey do
      define(:register_operator_passkey, action: :register, args: [:challenge_id, :response])
      define(:my_operator_passkeys, action: :mine)
      define(:rename_operator_passkey, action: :rename, args: [:name])
      define(:remove_operator_passkey, action: :remove)
    end

    resource Lagrange.Operators.Operator do
      define(:create_operator, action: :create, args: [:email])
      define(:get_operator_by_email, action: :by_email, args: [:email], get?: true)
      define(:disable_operator, action: :disable)
      define(:enable_operator, action: :enable)
      define(:grant_agent_configuration, action: :grant_agent_configuration)
      define(:revoke_agent_configuration, action: :revoke_agent_configuration)

      define(:enroll_operator_with_passkey,
        action: :enroll_with_passkey,
        args: [:token, :challenge_id, :response]
      )

      # Read by `Lagrange.Operators.Commands.backfill_studio_accounts/0`.
      define(:list_operators, action: :read)
      # Read by the template save and the handoff for a studio account's operator.
      define(:get_operator, action: :read, get_by: [:id])
    end

    resource Lagrange.Operators.Token

    resource Lagrange.Operators.AuditEvent do
      define(:record_audit_event, action: :record)
    end
  end

  @doc "The Oban crontab of this context's sweeps."
  @spec crontab() :: [{String.t(), module()}]
  def crontab, do: [{"*/15 * * * *", Lagrange.Operators.Workers.PasskeyChallengeExpiryWorker}]
end
