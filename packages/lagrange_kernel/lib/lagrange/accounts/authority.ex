defmodule Lagrange.Accounts.Authority do
  @moduledoc """
  A product's own access model over the platform's member actions
  (`accounts/FR-056`, `FR-057`, `FR-058`), named by the product declaration's
  `identity` `authority` option.

  `allow?/4` is asked only for a member of the organization, after the
  platform's own member check passed; the operator bypass never asks it.
  `action` is the Ash action's name. `target` is the row a row action
  changes (a `Lagrange.Accounts.Membership` for `:withdraw`, a
  `Lagrange.Accounts.EmailDomainClaim` for `:set_joining` and `:release`),
  and the resource module for a create or a read. Only `true` admits: a
  raise, an exit or any other answer refuses, and the refusal is logged
  with the action and the organization.

  `granted/3` runs inside the grant's transaction, in the caller's process,
  with the membership, how it was granted and the grant's changeset; anything
  but `:ok` rolls the grant back. `:grant` upserts, so a repeated grant of the
  same membership calls it again.
  """

  require Logger

  alias Lagrange.Accounts.Membership
  alias Lagrange.Accounts.User

  @type via :: :creation | :invitation | :domain | :platform

  @callback allow?(
              actor :: User.t(),
              organization :: Ash.UUID.t(),
              action :: atom(),
              target :: struct() | module()
            ) :: boolean()

  @callback granted(membership :: Membership.t(), via :: via(), changeset :: Ash.Changeset.t()) ::
              :ok | {:error, term()}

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
end
