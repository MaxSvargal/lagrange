defmodule LagrangeWeb.SessionBinding do
  @moduledoc """
  Binds a session to an organization for a product's own pages
  (`web-shell/FR-446`): the binding check, its telemetry and the session
  write in one call, and the statuses a product answers a refusal with.
  The product draws the picker, the invitation and the refusal.
  """
  @moduledoc tier: :public

  alias Lagrange.Accounts.Binding
  alias Lagrange.Accounts.OrganizationCreation
  alias Lagrange.Accounts.Telemetry
  alias Lagrange.Product.Declaration

  @doc """
  Binds the session to `tenant_id` when `Lagrange.Accounts.Binding.bind/2`
  admits it, telling telemetry of a first binding or a switch
  (`accounts/FR-063`). Answers the conn and where to go next: the session's
  `:return_to`, taken out of it, or the product's home.
  """
  @spec enter(Plug.Conn.t(), Lagrange.Accounts.User.t(), Ash.UUID.t()) ::
          {:ok, Plug.Conn.t(), String.t()} | {:error, atom()}
  def enter(conn, user, tenant_id) do
    previous = Plug.Conn.get_session(conn, "tenant_id")

    case Binding.bind(user, tenant_id) do
      {:ok, _scope} ->
        return_to = Plug.Conn.get_session(conn, :return_to) || Declaration.identity().home

        # The start, and on a switch the end, are told where the bound
        # session is recorded (`accounts/FR-072`), for `user`.
        conn =
          conn
          |> Plug.Conn.assign(:current_user, user)
          |> LagrangeWeb.TenantSession.bind(tenant_id)
          |> Plug.Conn.delete_session(:return_to)

        announce(user, previous, tenant_id)
        {:ok, conn, return_to}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp announce(_user, previous, tenant_id) when previous in [nil, "", tenant_id], do: :ok

  defp announce(user, previous, tenant_id),
    do: Telemetry.organization_switched(user.id, previous, tenant_id)

  @doc "The status for a refused binding, the same `LagrangeWeb.Plugs.LoadScope` uses."
  @spec refusal_status(atom()) :: pos_integer()
  def refusal_status(:not_a_member), do: 403
  def refusal_status(:not_bound), do: 400
  def refusal_status(:tenant_not_found), do: 404
  def refusal_status(:tenant_provisioning), do: 503
  def refusal_status(:tenant_suspended), do: 403
  def refusal_status(:tenant_offboarding), do: 410
  def refusal_status(_other), do: 403

  @doc """
  The status for a refused `Lagrange.Accounts.OrganizationCreation.create/2`,
  given its `refusal/1`; `nil` is an infrastructure failure.
  """
  @spec creation_status(atom() | nil) :: pos_integer()
  def creation_status(nil), do: 500
  def creation_status(:name_taken), do: 409
  def creation_status(:name_required), do: 400
  def creation_status(:name_too_long), do: 400
  def creation_status(:name_invalid_characters), do: 400
  def creation_status(:organization_limit_reached), do: 429
  def creation_status(:organization_provisioning), do: 503
  def creation_status(:name_recovering), do: 503
  def creation_status(_other), do: 422

  @doc """
  The organization creation form, `as: :organization`, holding a refused
  `name` cut to the bound so an oversized payload is not echoed.
  """
  @spec creation_form(term()) :: Phoenix.HTML.Form.t()
  def creation_form(name \\ nil) do
    name =
      if is_binary(name) and String.valid?(name),
        do: String.slice(name, 0, OrganizationCreation.name_max_length()),
        else: ""

    Phoenix.Component.to_form(%{"name" => name}, as: :organization)
  end
end
