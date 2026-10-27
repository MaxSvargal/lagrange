defmodule LagrangeAdminWeb.TenantLive.Page do
  @moduledoc """
  `/tenants/:id`: one tenant's page, read-only but for its lifecycle.

  It shows members, pending invitations, token consumption this period and
  last, each section the product declares (`LagrangeAdminWeb.TenantSection`,
  `admin-console/FR-059`), and audit events. Members, declared sections and
  events are keyset-paged streams. Opening the page records the operator's
  read of the tenant, once an hour.

  Suspend, resume, offboard, set plan and clear plan override are offered per
  `LagrangeAdminWeb.TenantLive.offer?/2`; each asks for a reason, offboarding also
  for the organization's name and setting the plan for the plan.
  A pending invitation can be resent. The write is the `"item-action"` event,
  so the admin's guard hook enforces the offer and step-up
  (`LagrangeAdminWeb.LiveResource`).
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  require Ash.Query
  require Logger

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Membership
  alias Lagrange.Operators.Audit
  alias Lagrange.Operators.AuditEvent
  alias Lagrange.Tenancy.Tenant
  alias LagrangeAdminWeb.Format
  alias LagrangeAdminWeb.ItemAction
  alias LagrangeAdminWeb.ProductAdmin.Info
  alias LagrangeAdminWeb.StepUp
  alias LagrangeAdminWeb.TenantLive

  alias LagrangeAdminWeb.TenantLive.{
    Badges,
    ClearPlanOverride,
    Offboard,
    OverridePlan,
    Resend,
    Resume,
    Suspend
  }

  @page 20
  @lifecycle [
    suspend: Suspend,
    resume: Resume,
    offboard: Offboard,
    override_plan: OverridePlan,
    clear_plan_override: ClearPlanOverride
  ]
  @plans Enum.map(Lagrange.Tenancy.Plans.keys(), &Atom.to_string/1)
  @sections [:members, :events]
  @say_why "Say why. The reason goes into the audit log."

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    operator = socket.assigns.current_user

    case Ash.get(Tenant, id, actor: operator) do
      {:ok, tenant} ->
        if connected?(socket), do: Audit.record_read(operator, "/tenants/#{tenant.id}", tenant.id)

        {:ok,
         socket
         |> assign(page_title: tenant.name, live_resource: TenantLive, dialog: nil)
         |> assign(tenant_sections: Info.tenant_sections(Info.configured()), declared: %{})
         |> load(tenant)}

      {:error, _not_found} ->
        {:ok,
         socket
         |> put_flash(:error, "That tenant does not exist.")
         |> push_navigate(to: ~p"/tenants")}
    end
  end

  # Everything the page shows, read afresh: after an action the state, the
  # offered actions, the invitations and the audit events have all moved.
  defp load(socket, tenant) do
    operator = socket.assigns.current_user
    invitations = invitations(tenant, operator)

    socket
    |> assign(tenant: tenant, invitations: invitations)
    |> assign(consumption: consumption(tenant, operator))
    |> assign(item_actions: offered(tenant, invitations))
    |> then(&assign(&1, lifecycle: lifecycle(&1.assigns.item_actions)))
    |> then(fn socket -> Enum.reduce(sections(socket), socket, &first_page(&2, &1)) end)
  end

  # A section is a stream of rows and an assign of what the page knows about
  # it: the cursor for the next page, a read error, and whether it is empty.
  defp first_page(socket, section) do
    %{rows: rows} = page = page(socket, section, nil)

    socket
    |> put_meta(section, Map.put(Map.delete(page, :rows), :empty?, rows == []))
    |> stream(section, rows, reset: true, dom_id: &"#{section}-#{&1.id}")
  end

  defp sections(socket), do: @sections ++ Enum.map(socket.assigns.tenant_sections, & &1.name)

  defp put_meta(socket, section, meta) when section in @sections,
    do: assign(socket, section, meta)

  defp put_meta(socket, section, meta),
    do: update(socket, :declared, &Map.put(&1, section, meta))

  defp meta(socket, section) when section in @sections, do: socket.assigns[section]
  defp meta(socket, section), do: socket.assigns.declared[section]

  defp offered(tenant, invitations) do
    lifecycle =
      for {key, module} <- @lifecycle,
          TenantLive.offer?(key, tenant),
          do: {key, %{module: module}}

    if invitations == [], do: lifecycle, else: lifecycle ++ [resend: %{module: Resend}]
  end

  defp lifecycle(item_actions),
    do: for({key, %{module: module}} <- item_actions, key != :resend, do: {key, module})

  ## Reads

  defp page(socket, section, after_cursor) do
    %{tenant: tenant, current_user: operator} = socket.assigns
    {query, actor} = query(socket, section, tenant, operator)
    options = if after_cursor, do: [limit: @page, after: after_cursor], else: [limit: @page]

    case Ash.read(query, actor: actor, page: options) do
      {:ok, %{results: rows, more?: more?}} ->
        %{rows: rows, next: more? && List.last(rows).__metadata__.keyset, error: nil}

      {:error, error} ->
        %{rows: [], next: nil, error: ItemAction.message(error)}
    end
  rescue
    error ->
      Logger.error(
        "tenant page section #{section} failed: #{Exception.format(:error, error, __STACKTRACE__)}"
      )

      %{rows: [], next: nil, error: Exception.message(error)}
  end

  defp query(socket, section, tenant, operator) do
    case Enum.find(socket.assigns.tenant_sections, &(&1.name == section)) do
      nil -> query(section, tenant, operator)
      declared -> declared.module.query(tenant, operator)
    end
  end

  defp query(:members, tenant, operator) do
    query =
      Membership
      |> Ash.Query.filter(tenant_id == ^tenant.id)
      |> Ash.Query.sort(granted_at: :asc)
      |> Ash.Query.load(user: [:last_signed_in_at])

    {query, operator}
  end

  defp query(:events, tenant, operator) do
    query =
      AuditEvent
      |> Ash.Query.filter(tenant_id == ^tenant.id)
      |> Ash.Query.sort(inserted_at: :desc)
      |> Ash.Query.load(:operator)

    {query, operator}
  end

  defp invitations(tenant, operator) do
    case Accounts.outstanding_invitations_in(tenant.id, actor: operator) do
      {:ok, invitations} -> invitations
      {:error, _error} -> []
    end
  end

  # This period comes from `Lagrange.Billing.current_periods/1`; the previous
  # one is the month before.
  defp consumption(tenant, operator) do
    {from, to} = Map.fetch!(Lagrange.Billing.current_periods([tenant.id]), tenant.id)

    for {label, {from, to}} <- [
          {"This period", {from, to}},
          {"Previous period", {DateTime.shift(from, month: -1), from}}
        ] do
      totals =
        case Lagrange.Metering.period_totals(to_string(tenant.id), from, to, actor: operator) do
          {:ok, totals} -> totals
          {:error, _error} -> %{}
        end

      %{
        label: label,
        from: from,
        to: to,
        platform: Map.get(totals, :platform_supplied, 0),
        own: Map.get(totals, :tenant_supplied, 0)
      }
    end
  end

  ## Events

  @impl true
  def handle_event("more", %{"section" => name}, socket) do
    # An unknown section, or one read to its end, has nothing more to read.
    with section when not is_nil(section) <-
           Enum.find(sections(socket), &(Atom.to_string(&1) == name)),
         %{next: next} = meta when not is_nil(next) <- meta(socket, section) do
      %{rows: rows} = more = page(socket, section, next)

      {:noreply,
       socket
       |> put_meta(section, %{meta | next: more.next, error: more.error})
       |> stream(section, rows)}
    else
      _nothing_more -> {:noreply, socket}
    end
  end

  def handle_event("dialog", %{"key" => key} = params, socket) do
    case offered_key(socket, key) do
      nil ->
        {:noreply, socket}

      key ->
        {:noreply,
         assign(socket, :dialog, %{
           key: key,
           target: params["target"],
           error: nil,
           name: "",
           plan: ""
         })}
    end
  end

  def handle_event("dialog-cancel", _params, socket), do: {:noreply, assign(socket, :dialog, nil)}

  def handle_event("dialog-change", %{"item" => item}, %{assigns: %{dialog: %{}}} = socket) do
    {:noreply,
     update(
       socket,
       :dialog,
       &%{&1 | name: item["confirm_name"] || "", plan: item["plan"] || ""}
     )}
  end

  def handle_event("dialog-change", _params, socket), do: {:noreply, socket}

  def handle_event("dialog-submit", %{"action-key" => key} = params, socket) do
    item = Map.get(params, "item", %{})

    case offered_key(socket, key) do
      nil ->
        {:noreply, socket}

      key ->
        cond do
          item |> Map.get("reason", "") |> String.trim() == "" ->
            {:noreply, dialog_error(socket, key, item, @say_why)}

          key == :override_plan and Map.get(item, "plan") not in @plans ->
            {:noreply, dialog_error(socket, key, item, "Choose a plan.")}

          step_up?(socket, key) ->
            {:noreply, LagrangeAdminWeb.ScreenGuard.ask_step_up(socket, "item-action", params)}

          true ->
            handle_event("item-action", params, socket)
        end
    end
  end

  # From the dialog, or from the guard hook retrying it after a code; the hook
  # refuses a key this page does not offer.
  def handle_event("item-action", %{"action-key" => key} = params, socket) do
    item = Map.get(params, "item", %{})
    reason = item |> Map.get("reason", "") |> String.trim()
    key = offered_key(socket, key)

    case act(socket, key, reason, item) do
      {:ok, label} ->
        {:ok, tenant} =
          Ash.get(Tenant, socket.assigns.tenant.id, actor: socket.assigns.current_user)

        {:noreply,
         socket |> assign(:dialog, nil) |> put_flash(:info, "#{label}: done.") |> load(tenant)}

      {:error, message} ->
        {:noreply, socket |> refresh_invitations(key) |> dialog_error(key, item, message)}
    end
  end

  # A refused resend means the page's list is older than the invitations.
  defp refresh_invitations(socket, :resend) do
    case Ash.get(Tenant, socket.assigns.tenant.id, actor: socket.assigns.current_user) do
      {:ok, tenant} -> load(socket, tenant)
      {:error, _gone} -> socket
    end
  end

  defp refresh_invitations(socket, _key), do: socket

  defp dialog_error(socket, key, item, message) do
    dialog = %{
      key: key,
      target: item["target"],
      error: message,
      name: item["confirm_name"] || "",
      plan: item["plan"] || ""
    }

    assign(socket, :dialog, dialog)
  end

  defp step_up?(%{assigns: %{item_actions: actions, current_user: operator}}, key),
    do:
      StepUp.sensitive?(TenantLive, List.keyfind(actions, key, 0)) and
        not StepUp.fresh?(operator)

  defp offered_key(%{assigns: %{item_actions: actions}}, key) do
    Enum.find_value(actions, fn {name, _action} -> Atom.to_string(name) == key && name end)
  end

  defp act(_socket, _key, "", _item), do: {:error, @say_why}

  defp act(socket, :resend, reason, %{"target" => id}) do
    %{invitations: invitations, current_user: operator} = socket.assigns

    case Enum.find(invitations, &(&1.id == id)) do
      nil -> {:error, "That invitation is no longer pending."}
      invitation -> write(invitation, :resend, operator, reason, [], "Resend")
    end
  end

  defp act(socket, key, reason, item)
       when key in [:suspend, :resume, :offboard, :override_plan, :clear_plan_override] do
    %{tenant: tenant, current_user: operator} = socket.assigns
    write(tenant, key, operator, reason, [arguments: arguments(key, item)], label(key))
  end

  defp act(_socket, _key, _reason, _item), do: {:error, "That action is not available."}

  defp arguments(:offboard, item), do: %{confirm_name: item["confirm_name"] || ""}
  defp arguments(:override_plan, item), do: %{plan: item["plan"]}
  defp arguments(_key, _item), do: %{}

  defp write(record, action, operator, reason, opts, label) do
    case ItemAction.write(record, action, operator, reason, opts) do
      {:ok, _record} -> {:ok, label}
      {:error, error} -> {:error, failure(action, label, error)}
    end
  end

  defp failure(:resend, label, error) do
    case Lagrange.Accounts.Invitation.refusal(error) do
      :superseded ->
        "#{label} failed: that invitation was already resent. The list now shows the current one."

      :already_accepted ->
        "#{label} failed: that invitation was already accepted."

      :expired ->
        "#{label} failed: that invitation has expired."

      _other ->
        "#{label} failed: #{ItemAction.message(error)}"
    end
  end

  defp failure(_action, label, error), do: "#{label} failed: #{ItemAction.message(error)}"

  defp label(key), do: Keyword.fetch!(@lifecycle, key).label(%{}, nil)

  ## Rendering

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.admin
      socket={@socket}
      flash={@flash}
      fluid?={false}
      live_resource={nil}
      sidebar_open={@sidebar_open}
      preferences_manifest={@preferences_manifest}
      current_url={@current_url}
      step_up={assigns[:step_up]}
    >
      <div class="space-y-6">
        <.link navigate={~p"/tenants"} class="link link-hover text-sm text-base-content/70">
          <.icon name="hero-arrow-left" class="size-4" /> Tenants
        </.link>

        <header class="flex flex-wrap items-start justify-between gap-4">
          <div class="space-y-1">
            <h1 id="tenant-name" class="text-2xl font-semibold">{@tenant.name}</h1>
            <div class="flex flex-wrap items-center gap-2 text-sm text-base-content/70">
              <Badges.state item={@tenant} />
              <Badges.house item={@tenant} />
              <span id="tenant-plan">
                Plan: {@tenant.plan || "none"}
                <span :if={@tenant.plan_override} class="badge badge-warning badge-sm">
                  Set by an operator: {@tenant.plan_override_reason}
                </span>
              </span>
              <span>Created {Format.date(@tenant.inserted_at)}</span>
            </div>
          </div>
          <div class="flex flex-wrap gap-2">
            <button
              :for={{key, module} <- @lifecycle}
              id={"tenant-action-#{key}"}
              type="button"
              class={["btn btn-sm", key == :offboard && "btn-error btn-outline"]}
              phx-click="dialog"
              phx-value-key={key}
            >
              <.icon name={module.icon_name()} class="size-4" /> {module.label(%{}, @tenant)}
            </button>
          </div>
        </header>

        <.card id="consumption" title="Token consumption">
          <.table
            id="consumption-rows"
            rows={@consumption}
            class="table table-sm"
            row_attrs={fn row -> %{"id" => "consumption-#{slug(row.label)}"} end}
          >
            <:col :let={row} label="Period">
              {row.label}
              <span class="text-base-content/60 text-xs">
                {Format.date(row.from)} – {Format.date(row.to)}
              </span>
            </:col>
            <:col :let={row} label="Platform-funded">{Format.number(row.platform)}</:col>
            <:col :let={row} label="Own credentials">{Format.number(row.own)}</:col>
          </.table>
        </.card>

        <.section
          id="members"
          title="Members"
          section={@members}
          rows={@streams.members}
          empty="No members."
        >
          <:head>
            <th>Email</th><th>Member since</th><th>Last sign-in</th><th></th>
          </:head>
          <:row :let={membership}>
            <td>{membership.user.email}</td>
            <td>{Format.date(membership.granted_at)}</td>
            <td>{Format.datetime(membership.user.last_signed_in_at) || "Never"}</td>
            <td>
              <span :if={membership.user.sign_in_locked_at} class="badge badge-error badge-sm">
                Locked
              </span>
            </td>
          </:row>
        </.section>

        <.card id="invitations" title="Pending invitations">
          <p :if={@invitations == []} class="text-base-content/70">None.</p>
          <.table
            :if={@invitations != []}
            id="invitations-rows"
            rows={@invitations}
            class="table table-sm"
            row_attrs={fn invitation -> %{"id" => "invitation-#{invitation.id}"} end}
          >
            <:col :let={invitation} label="Email">{invitation.email}</:col>
            <:col :let={invitation} label="Expires" attrs={%{"class" => "expires"}}>
              {Format.datetime(invitation.expires_at)}
            </:col>
            <:col :let={invitation} label="" attrs={%{"class" => "text-right"}}>
              <button
                id={"resend-#{invitation.id}"}
                type="button"
                class="btn btn-ghost btn-xs"
                phx-click="dialog"
                phx-value-key="resend"
                phx-value-target={invitation.id}
              >
                <.icon name="hero-paper-airplane" class="size-4" /> Resend
              </button>
            </:col>
          </.table>
        </.card>

        <.section
          :for={declared <- @tenant_sections}
          id={Atom.to_string(declared.name)}
          title={declared.module.title()}
          section={@declared[declared.name]}
          rows={@streams[declared.name]}
          empty={declared.module.empty()}
        >
          <:head>
            <th :for={{label, _value} <- declared.module.columns()}>{label}</th>
          </:head>
          <:row :let={row}>
            <td :for={{_label, value} <- declared.module.columns()}>{value.(row)}</td>
          </:row>
        </.section>

        <.section
          id="events"
          title="Audit events"
          section={@events}
          rows={@streams.events}
          empty="Nothing recorded yet."
        >
          <:head>
            <th>When</th><th>Action</th><th>Operator</th><th>Reason</th>
          </:head>
          <:row :let={event}>
            <td>{Format.datetime(event.inserted_at)}</td>
            <td>{event.action}</td>
            <td>{event.operator && event.operator.email}</td>
            <td>{event.reason}</td>
          </:row>
        </.section>
      </div>

      <.dialog
        :if={@dialog && !assigns[:step_up]}
        dialog={@dialog}
        tenant={@tenant}
        invitations={@invitations}
      />
    </Layouts.admin>
    """
  end

  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :section, :map, required: true
  attr :rows, :any, required: true, doc: "the section's stream"
  attr :empty, :string, required: true
  slot :head, required: true
  slot :row, required: true

  defp section(assigns) do
    ~H"""
    <.card id={@id}>
      <h2 class="card-title">{@title}</h2>
      <p :if={@section.error} class="text-error">Could not read this: {@section.error}</p>
      <p :if={!@section.error and @section.empty?} class="text-base-content/70">{@empty}</p>
      <table :if={!@section.empty?} class="table table-sm">
        <thead>
          <tr>{render_slot(@head)}</tr>
        </thead>
        <tbody id={"#{@id}-rows"} phx-update="stream">
          <tr :for={{dom_id, row} <- @rows} id={dom_id}>{render_slot(@row, row)}</tr>
        </tbody>
      </table>
      <div :if={@section.next} class="card-actions justify-center">
        <button type="button" class="btn btn-ghost btn-sm" phx-click="more" phx-value-section={@id}>
          Show more
        </button>
      </div>
    </.card>
    """
  end

  attr :dialog, :map, required: true
  attr :tenant, :map, required: true
  attr :invitations, :list, required: true

  defp dialog(assigns) do
    assigns =
      assign(assigns,
        title: title(assigns.dialog, assigns.invitations),
        mismatch?:
          assigns.dialog.key == :offboard and assigns.dialog.name != "" and
            String.trim(assigns.dialog.name) != assigns.tenant.name
      )

    ~H"""
    <.modal id="action-dialog" aria-labelledby="action-title">
      <h3 id="action-title" class="text-lg font-semibold">{@title}</h3>
      <p class="py-2 text-base-content/70">{explanation(@dialog.key)}</p>
      <form id="action-form" phx-submit="dialog-submit" phx-change="dialog-change" class="space-y-3">
        <input type="hidden" name="action-key" value={@dialog.key} />
        <input :if={@dialog.target} type="hidden" name="item[target]" value={@dialog.target} />
        <label :if={@dialog.key == :override_plan} class="block space-y-1">
          <span class="text-sm">Plan</span>
          <select name="item[plan]" class="select w-full">
            <option value="">Choose a plan</option>
            <option
              :for={key <- plans()}
              value={key}
              selected={@dialog.plan == key}
            >
              {Lagrange.Tenancy.Plans.label(key)}
            </option>
          </select>
        </label>
        <label :if={@dialog.key == :offboard} class="block space-y-1">
          <span class="text-sm">Organization name, typed exactly</span>
          <input
            type="text"
            name="item[confirm_name]"
            value={@dialog.name}
            autocomplete="off"
            class={["input w-full", @mismatch? && "input-warning"]}
          />
          <span :if={@mismatch?} id="name-mismatch" class="text-warning text-sm">
            That is not this organization's name.
          </span>
        </label>
        <label class="block space-y-1">
          <span class="text-sm">Reason</span>
          <textarea name="item[reason]" class="textarea w-full" required></textarea>
        </label>
        <p :if={@dialog.error} id="action-error" class="text-error text-sm">{@dialog.error}</p>
        <div class="modal-action">
          <button type="button" class="btn btn-ghost" phx-click="dialog-cancel">Cancel</button>
          <button
            type="submit"
            class={["btn", (@dialog.key == :offboard && "btn-error") || "btn-primary"]}
          >
            {confirm_label(@dialog.key)}
          </button>
        </div>
      </form>
    </.modal>
    """
  end

  defp title(%{key: :resend, target: id}, invitations) do
    case Enum.find(invitations, &(&1.id == id)) do
      nil -> "Resend the invitation"
      invitation -> "Resend the invitation to #{invitation.email}"
    end
  end

  defp title(%{key: :override_plan}, _invitations), do: "Set this organization's plan"

  defp title(%{key: :clear_plan_override}, _invitations),
    do: "Clear this organization's plan override"

  defp title(%{key: key}, _invitations), do: "#{label(key)} this organization"

  defp plans, do: @plans

  defp explanation(:offboard), do: Offboard.confirm(%{})

  defp explanation(:resend),
    do:
      "The invitee gets a new link with a fresh expiry; the link they have stops working. " <>
        "Say why. The reason goes into the audit log."

  defp explanation(key), do: Keyword.fetch!(@lifecycle, key).confirm(%{})

  defp confirm_label(:resend), do: "Resend"
  defp confirm_label(key), do: label(key)

  defp slug(label), do: label |> String.downcase() |> String.replace(" ", "-")
end
