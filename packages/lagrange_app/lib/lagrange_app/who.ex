defmodule LagrangeApp.Who do
  @moduledoc """
  The scope a generated application reads a person's rows in
  (`design/FR-336`, `design/FR-337`): the signed-in account as the actor,
  the organization as its tenant. A `who` is any map with `:user` and
  `:organization_id`.
  """

  @type scope :: keyword() | nil
  @type read :: (keyword() -> {:ok, list()} | {:error, term()})

  @doc "`read` with `scope` added to its options; without a scope, a read of no rows."
  @spec as(scope(), read()) :: read()
  def as(nil, _read), do: fn _opts -> {:ok, []} end
  def as(scope, read), do: &read.(&1 ++ scope)

  @doc "The signed-in account as the actor, or nil."
  @spec person(map()) :: scope()
  def person(%{user: %{} = user}), do: [actor: user]
  def person(_who), do: nil

  @doc "The signed-in account as the actor in its organization as the tenant, or nil."
  @spec member(map()) :: scope()
  def member(%{user: %{} = user, organization_id: organization}) when is_binary(organization),
    do: [actor: user, tenant: organization]

  def member(_who), do: nil

  @doc "The signed-in account's id, or nil."
  @spec user_id(map()) :: term()
  def user_id(%{user: %{id: id}}), do: id
  def user_id(_who), do: nil
end
