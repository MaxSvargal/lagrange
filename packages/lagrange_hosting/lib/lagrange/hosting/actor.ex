defmodule Lagrange.Hosting.Actor do
  @moduledoc """
  The one seam the product calls `Lagrange.Hosting`'s actor-scoped resources through.

  `AshSandbox.Internal.OwnerCheck` reads `actor.owner_ref`, which
  `Lagrange.Scope`'s real actor never carries. This is not a second authorization
  filter; it is the value the `Project` and `Environment` policies already
  filter on.

  Build `%{owner_ref: ...}` nowhere else, so an actor-shape change is one diff.
  """
  @moduledoc tier: :public
  alias Lagrange.Scope

  @spec build(Scope.t()) :: %{owner_ref: String.t()}
  def build(%Scope{} = scope), do: %{owner_ref: Scope.tenant_id(scope)}

  @doc """
  The actor for one tenant's projects whatever the tenant's state: an operator
  reads a suspended tenant's projects too, and
  `Lagrange.Scope.for_tenant/2` refuses a tenant that is not active.
  """
  @spec for_tenant_id(Ash.UUID.t()) :: %{owner_ref: String.t()}
  def for_tenant_id(tenant_id) when is_binary(tenant_id), do: %{owner_ref: tenant_id}

  @doc """
  The platform's own actor for hosting bookkeeping no tenant owns. It passes
  `Lagrange.Resource.OperatorAccess`'s platform-admin bypass and no owner check.
  """
  @spec platform() :: %{id: :hosting, platform_admin?: true}
  def platform, do: %{id: :hosting, platform_admin?: true}

  @doc "Who the scope's person is in a row's `set_by` or `changed_by`: `person:<id>`."
  @spec person(Scope.t()) :: String.t()
  def person(%Scope{actor: %{id: id}}), do: "person:#{id}"
  def person(_scope), do: "person:unknown"

  @doc "The project `actor` owns, or `{:error, :not_found}` for any refusal."
  @spec fetch_project(String.t(), map()) :: {:ok, struct()} | {:error, :not_found}
  def fetch_project(project_id, actor) do
    case Lagrange.Hosting.get_project(project_id, actor: actor) do
      {:ok, project} -> {:ok, project}
      {:error, _refused} -> {:error, :not_found}
    end
  end
end
