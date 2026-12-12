defmodule Lagrange.Accounts.Authority do
  @moduledoc """
  A product's own access model over the platform's member actions
  (`accounts/FR-056`, `FR-057`, `FR-058`), named by the product declaration's
  `identity` `authority` option.

  `allow?/4` is asked only for a member of the organization, after the
  platform's own member check passed; the operator bypass never asks it.
  `action` is the Ash action's name. `target` is the row a row action
  changes (a `Lagrange.Accounts.Membership` for `:withdraw`),
  and the resource module for a create or a read. Only `true` admits: a
  raise, an exit or any other answer refuses, and the refusal is logged
  with the action and the organization.

  `granted/3` runs inside the grant's transaction, in the caller's process,
  with the membership, how it was granted and the grant's changeset; anything
  but `:ok` rolls the grant back. `:grant` upserts, so a repeated grant of the
  same membership calls it again.

  The sign-in callbacks are optional (`accounts/FR-060`, `FR-061`); a
  product that leaves one out keeps the platform's behaviour. `admit/2` is
  asked when a member binds a session to an organization, after the
  membership check and never for an operator: `:admit` binds,
  `:change_password` holds the binding until a new password is set, and
  `{:refuse, message}` leaves the person unbound with `message` shown. A
  raise, an exit or any other answer refuses, and is logged.

  `judge_password/2` is asked for each organization the person belongs to
  when registration, a reset or a change sets a new password: `:ok`
  accepts, `{:error, message}` refuses it with `message` on the password
  field. A raise, an exit or any other answer refuses, and is logged.
  `judge_password/3` is asked instead when exported, with the person first
  (`nil` before the account exists) (`accounts/FR-069`). It is also asked
  with the password a person signs in with (`accounts/FR-070`): a refusal
  holds that organization's binding until a new password is set, and a
  raise or any other answer is logged and holds nothing.

  `password_set/2` is asked once per registration, change or reset that
  sets a password, inside its transaction and after the new hash is
  written, with the person and how the password was set (`accounts/FR-069`).
  Anything but `:ok`, a raise included, rolls the write back.

  `idle_after/1` is asked for an organization's idle limit
  (`accounts/FR-062`): a `Duration` ends a session bound to it once no
  request from the person has arrived for that long, and `:never` keeps it.
  A raise, an exit or any other answer is logged and read as `:never`: the
  limit is the product's convenience, and a broken one must not sign every
  member out at each request.
  """

  require Logger

  alias Lagrange.Accounts.Membership
  alias Lagrange.Accounts.User

  @type via :: :creation | :invitation | :platform
  @type password_via :: :registration | :change | :reset

  @callback allow?(
              actor :: User.t(),
              organization :: Ash.UUID.t(),
              action :: atom(),
              target :: struct() | module()
            ) :: boolean()

  @callback granted(membership :: Membership.t(), via :: via(), changeset :: Ash.Changeset.t()) ::
              :ok | {:error, term()}

  @callback admit(user :: User.t(), organization :: Ash.UUID.t()) ::
              :admit | :change_password | {:refuse, String.t()}

  @callback judge_password(password :: String.t(), organization :: Ash.UUID.t()) ::
              :ok | {:error, String.t()}

  @callback judge_password(
              user :: User.t() | nil,
              password :: String.t(),
              organization :: Ash.UUID.t()
            ) :: :ok | {:error, String.t()}

  @callback password_set(user :: User.t(), via :: password_via()) :: :ok | {:error, term()}

  @callback idle_after(organization :: Ash.UUID.t()) :: Duration.t() | :never

  @optional_callbacks admit: 2,
                      judge_password: 2,
                      judge_password: 3,
                      password_set: 2,
                      idle_after: 1

  defp configured, do: Lagrange.Config.product_fact([:identity], :authority)

  # Whether the configured authority admits `actor` to `action` on
  # `organization`: `true` when no authority is named.
  @doc false
  @spec allow?(User.t(), Ash.UUID.t(), atom(), struct() | module()) :: boolean()
  def allow?(actor, organization, action, target) do
    case configured() do
      nil -> true
      authority -> ask(authority, actor, organization, action, target)
    end
  end

  defp ask(authority, actor, organization, action, target) do
    case safely(fn -> authority.allow?(actor, organization, action, target) end) do
      {:ok, true} ->
        true

      outcome ->
        Logger.warning(
          "product authority refused #{inspect(action)} in organization #{organization}: " <>
            describe(outcome),
          authority: inspect(authority),
          action: action,
          tenant_id: organization
        )

        false
    end
  end

  defp safely(fun) do
    {:ok, fun.()}
  rescue
    exception -> {:raise, exception}
  catch
    kind, reason -> {kind, reason}
  end

  defp describe({:ok, answer}), do: "answered #{inspect(answer)}"
  defp describe({:raise, exception}), do: "raised #{inspect(exception.__struct__)}"
  defp describe({kind, _reason}), do: "#{kind}"

  # Tells the configured authority of a grant (`accounts/FR-058`); `:ok`
  # when it names none.
  @doc false
  @spec granted(Membership.t(), via(), Ash.Changeset.t()) :: :ok | {:error, term()}
  def granted(membership, via, changeset) do
    case configured() do
      nil -> :ok
      authority -> authority.granted(membership, via, changeset)
    end
  end

  # The configured authority's answer to a binding (`accounts/FR-060`):
  # `:admit` when it names none or leaves `admit/2` out.
  @doc false
  @spec admit(User.t(), Ash.UUID.t()) :: :admit | :change_password | {:refuse, String.t() | nil}
  def admit(user, organization) do
    case answer(:admit, [user, organization]) do
      :none -> :admit
      {:ok, :admit} -> :admit
      {:ok, :change_password} -> :change_password
      {:ok, {:refuse, message}} when is_binary(message) -> {:refuse, message}
      outcome -> failed(:admit, organization, outcome, {:refuse, nil})
    end
  end

  # The configured authority's judgement of a new password for
  # `organization` (`accounts/FR-061`, `FR-069`): `judge_password/3` when
  # exported, else `judge_password/2`, else `:ok`.
  @doc false
  @spec judge_password(User.t() | nil, String.t(), Ash.UUID.t()) ::
          :ok | {:error, String.t() | nil}
  def judge_password(user, password, organization) do
    case judgement(user, password, organization) do
      {:failed, outcome} -> failed(:judge_password, organization, outcome, {:error, nil})
      judged -> judged
    end
  end

  # The same judgement of the password a person signs in with
  # (`accounts/FR-070`): a raise or a malformed answer is logged and read
  # as `:failed`, which holds nothing.
  @doc false
  @spec judge_sign_in(User.t(), String.t(), Ash.UUID.t()) ::
          :ok | {:error, String.t()} | :failed
  def judge_sign_in(user, password, organization) do
    case judgement(user, password, organization) do
      {:failed, outcome} -> failed(:judge_password, organization, outcome, :failed)
      judged -> judged
    end
  end

  defp judgement(user, password, organization) do
    outcome =
      case answer(:judge_password, [user, password, organization]) do
        :none -> answer(:judge_password, [password, organization])
        outcome -> outcome
      end

    case outcome do
      :none -> :ok
      {:ok, :ok} -> :ok
      {:ok, {:error, message}} when is_binary(message) -> {:error, message}
      outcome -> {:failed, outcome}
    end
  end

  # Tells the configured authority that `user`'s password was set
  # (`accounts/FR-069`): `:ok` when it names none or leaves `password_set/2`
  # out.
  @doc false
  @spec password_set(User.t(), password_via()) :: :ok | :error
  def password_set(user, via) do
    case answer(:password_set, [user, via]) do
      :none ->
        :ok

      {:ok, :ok} ->
        :ok

      outcome ->
        Logger.warning(
          "product authority password_set refused for user #{user.id}: " <> describe(outcome),
          authority: inspect(configured()),
          callback: :password_set,
          via: via
        )

        :error
    end
  end

  # The configured authority's idle limit for `organization` in seconds
  # (`accounts/FR-062`): `:never` when it names none, leaves `idle_after/1`
  # out, or gives no duration.
  @doc false
  @spec idle_after(Ash.UUID.t()) :: pos_integer() | :never
  def idle_after(organization) do
    case answer(:idle_after, [organization]) do
      :none ->
        :never

      {:ok, :never} ->
        :never

      {:ok, %Duration{} = duration} ->
        seconds(duration, organization)

      outcome ->
        failed(:idle_after, organization, outcome, :never)
    end
  end

  defp seconds(duration, organization) do
    case div(to_timeout(duration), 1000) do
      seconds when seconds > 0 -> seconds
      _none -> failed(:idle_after, organization, {:ok, duration}, :never)
    end
  rescue
    ArgumentError -> failed(:idle_after, organization, {:ok, duration}, :never)
  end

  defp answer(callback, args) do
    with authority when not is_nil(authority) <- configured(),
         true <- Code.ensure_loaded?(authority),
         true <- function_exported?(authority, callback, length(args)) do
      safely(fn -> apply(authority, callback, args) end)
    else
      _absent -> :none
    end
  end

  defp failed(callback, organization, outcome, refusal) do
    Logger.warning(
      "product authority #{callback} refused in organization #{organization}: " <>
        describe(outcome),
      authority: inspect(configured()),
      callback: callback,
      tenant_id: organization
    )

    refusal
  end
end
