defmodule LagrangeWeb.OrganizationController do
  @moduledoc """
  The one place a session's organization binding is written.

  The binding lives in the session, not on `Lagrange.Accounts.User`, so two
  sessions of one person can be bound to two organizations. Only a `Plug` can
  write a session; switching is a navigation that tears down the LiveView bound
  to the old organization.

  `index/2` binds the only membership without asking, founds "Default" when
  there is none and no domain-join offer (`accounts/FR-016`), states the offer
  when there is one, and presents the choice when there are several. `bind/2`
  refuses rather than falls back to another organization; a refusal carries a
  status and an `x-axonn-binding-error` header, matching
  `LagrangeWeb.Plugs.LoadScope`. `create/2` is the way out of the no-membership
  outcome and lands in the new organization.
  """
  @moduledoc tier: :extension
  use LagrangeWeb, :controller

  alias Lagrange.Accounts.Binding
  alias Lagrange.Accounts.DomainJoining
  alias Lagrange.Accounts.OrganizationCreation
  alias Lagrange.Accounts.Telemetry
  alias Lagrange.Product.Declaration

  def index(conn, _params) do
    user = conn.assigns.current_user

    case Binding.resolve_default(user) do
      {:ok, tenant_id} ->
        bind_session(conn, user, tenant_id)

      {:error, :no_memberships} ->
        no_memberships(conn, user, DomainJoining.offers_for(user))

      {:error, :organization_not_chosen} ->
        render(conn, :index,
          organizations: Binding.organizations(user),
          offers: DomainJoining.offers_for(user),
          creation_form: creation_form()
        )
    end
  end

  # No offer: found "Default" and bind (`accounts/FR-016`). An offer keeps the
  # choice on screen, so a colleague's organization is not hidden behind an
  # empty one.
  defp no_memberships(conn, user, []) do
    case OrganizationCreation.create(user, "Default") do
      {:ok, %{tenant: tenant}} -> bind_session(conn, user, tenant.id)
      {:error, error} -> refuse_creation(conn, user, OrganizationCreation.refusal(error), nil)
    end
  end

  defp no_memberships(conn, user, offers) do
    # A stated outcome at 200: nothing went wrong. Never render the
    # organization-scoped surface empty.
    Telemetry.binding_refused(user.id, nil, :no_memberships)

    render(conn, :none, organizations: [], offers: offers, creation_form: creation_form())
  end

  def bind(conn, %{"tenant_id" => tenant_id}) do
    bind_session(conn, conn.assigns.current_user, tenant_id)
  end

  @doc """
  Joins an organization that admits this person's email domain, and binds this
  session to it, landing on the product's declared home.

  The tenant id is only a request: `DomainJoining.join/2` re-derives the offer
  and refuses one the person was never made, with nothing written.
  """
  def join(conn, %{"tenant_id" => tenant_id}) do
    user = conn.assigns.current_user

    case DomainJoining.join(user, tenant_id) do
      {:ok, _membership} ->
        bind_session(conn, user, tenant_id)

      {:error, reason} ->
        # One answer for every refusal: which clause failed is what someone
        # probing identifiers would want to learn.
        reason = if reason == :not_offered, do: :not_offered, else: :join_failed

        conn
        |> put_resp_header("x-axonn-join-error", to_string(reason))
        |> put_status(if(reason == :not_offered, do: 403, else: 500))
        |> render(:refused, reason: reason, message: nil, creation_form: creation_form())
    end
  end

  @doc """
  Creates an organization and binds this session to it.

  `Lagrange.Accounts.OrganizationCreation` makes the membership; this adds only
  the session write and redirect. A refusal re-renders the page the person was
  on, with a status and an `x-axonn-organization-error` header.
  """
  def create(conn, params) do
    user = conn.assigns.current_user
    name = submitted_name(params)

    case OrganizationCreation.create(user, name) do
      {:ok, %{tenant: tenant}} ->
        bind_session(conn, user, tenant.id)

      {:error, error} ->
        # `OrganizationCreation` already emitted the event; one act, one event.
        # `refusal/1` answering `nil` means an infrastructure failure, not a
        # refusal.
        refuse_creation(conn, user, OrganizationCreation.refusal(error), name)
    end
  end

  # A pattern match, not `Map.get/3`: a body of `organization=x` sends a string,
  # and a raise would read as an infrastructure failure. Any other shape is a
  # missing name.
  defp submitted_name(%{"organization" => %{"name" => name}}), do: name
  defp submitted_name(_params), do: nil

  defp refuse_creation(conn, user, reason, name) do
    organizations = Binding.organizations(user)
    template = if organizations == [], do: :none, else: :index

    conn
    |> put_resp_header("x-axonn-organization-error", to_string(reason || :creation_failed))
    |> put_status(creation_status_for(reason))
    |> render(template,
      organizations: organizations,
      offers: DomainJoining.offers_for(user),
      creation_form: creation_form(name),
      creation_error: reason || :creation_failed
    )
  end

  # The refused name comes back truncated, so an oversized payload is not
  # echoed, and only if valid UTF-8, since `String.slice/3` raises otherwise.
  @name_bound OrganizationCreation.name_max_length()

  defp creation_form(name \\ nil)

  defp creation_form(name) when is_binary(name) do
    if String.valid?(name) do
      build_form(String.slice(name, 0, @name_bound))
    else
      build_form("")
    end
  end

  defp creation_form(_name), do: build_form("")

  defp build_form(name) do
    Phoenix.Component.to_form(%{"name" => name}, as: :organization)
  end

  # Each status is a different thing to do next:
  # 400 edit the form; 409 lost to the state of the world; 429 the account has
  # had its share; 503 not yet; 422 any other refusal; 500 not a refusal but an
  # infrastructure failure.
  defp creation_status_for(nil), do: 500
  defp creation_status_for(:name_taken), do: 409
  defp creation_status_for(:name_required), do: 400
  defp creation_status_for(:name_too_long), do: 400
  defp creation_status_for(:name_invalid_characters), do: 400
  defp creation_status_for(:organization_limit_reached), do: 429
  defp creation_status_for(:organization_provisioning), do: 503

  # 503, not 409: the name is held by wreckage and will come free on its own.
  defp creation_status_for(:name_recovering), do: 503
  defp creation_status_for(_other), do: 422

  defp bind_session(conn, user, tenant_id) do
    previous = get_session(conn, "tenant_id")

    case Binding.bind(user, tenant_id) do
      {:ok, _scope} ->
        announce(user, previous, tenant_id)

        return_to = get_session(conn, :return_to) || Declaration.identity().home

        conn
        |> LagrangeWeb.TenantSession.bind(tenant_id)
        |> delete_session(:return_to)
        |> redirect(to: return_to)

      {:error, reason} ->
        # `Binding.bind/2` already emitted the refusal event. The creation form
        # rides along: an account whose only organization is unavailable lands
        # here from `index/2` and needs a way forward.
        conn
        |> put_resp_header("x-axonn-binding-error", to_string(reason))
        |> put_status(status_for(reason))
        |> render(:refused,
          reason: reason,
          message: product_message(user, tenant_id, reason),
          creation_form: creation_form()
        )
    end
  end

  # A switch and a first binding are counted apart. Re-binding to the organization already bound is neither.
  defp announce(user, previous, tenant_id) when previous in [nil, ""] do
    Telemetry.binding_established(user.id, tenant_id)
  end

  defp announce(user, previous, tenant_id) when previous == tenant_id do
    Telemetry.binding_established(user.id, tenant_id)
  end

  defp announce(user, previous, tenant_id) do
    Telemetry.binding_ended(user.id, previous, :switch)
    Telemetry.organization_switched(user.id, previous, tenant_id)
  end

  # The product's own words for its refusal (`accounts/FR-060`).
  defp product_message(user, tenant_id, :refused_by_product),
    do: Binding.refusal_message(user, tenant_id)

  defp product_message(_user, _tenant_id, _reason), do: nil

  # The same statuses `LagrangeWeb.Plugs.LoadScope` uses.
  defp status_for(:not_a_member), do: 403
  defp status_for(:not_bound), do: 400
  defp status_for(:tenant_not_found), do: 404
  defp status_for(:tenant_provisioning), do: 503
  defp status_for(:tenant_suspended), do: 403
  defp status_for(:tenant_offboarding), do: 410
  defp status_for(_other), do: 403
end
