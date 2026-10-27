defmodule LagrangeAdminWeb.OperatorLive.Permissions do
  @moduledoc """
  `/operators/permissions`: every operator's permissions (`operators/FR-012`).

  Every operator reads the panel. An operator holding a permission grants or
  revokes it, with a reason and a fresh second factor; the write runs as the
  operator through `Lagrange.Operators.Permissions.set/5`, so the resource's
  policy refuses anyone else. `"permission"` opens the act; the act itself is
  `"item-action"`, which the `:guard` hook retries after a code and refuses
  when a browser sends it.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  alias Lagrange.Operators.Operator
  alias Lagrange.Operators.Permissions
  alias LagrangeAdminWeb.Format
  alias LagrangeAdminWeb.StepUp

  @say_why "Say why: the reason is kept in the audit log."

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(page_title: "Operator permissions", permissions: Permissions.all(), dialog: nil)
     |> load()}
  end

  defp load(socket) do
    operators =
      Lagrange.Operators.list_operators!(
        actor: socket.assigns.current_user,
        query: [sort: [email: :asc]]
      )

    assign(socket, operators: operators)
  end

  @impl true
  def handle_event(
        "open",
        %{"operator_id" => id, "flag" => flag, "direction" => direction},
        socket
      ) do
    case target(socket, id, flag, direction) do
      {:ok, operator, permission, direction} ->
        dialog = %{operator: operator, permission: permission, direction: direction, error: nil}
        {:noreply, assign(socket, dialog: dialog)}

      :error ->
        {:noreply, put_flash(socket, :error, "That permission change is not available.")}
    end
  end

  def handle_event("cancel", _params, socket), do: {:noreply, assign(socket, dialog: nil)}

  def handle_event("permission", %{"reason" => reason} = params, socket) do
    cond do
      String.trim(reason) == "" ->
        {:noreply, update(socket, :dialog, &(&1 && %{&1 | error: @say_why}))}

      not StepUp.fresh?(socket.assigns.current_user) ->
        {:noreply, LagrangeAdminWeb.ScreenGuard.ask_step_up(socket, "item-action", params)}

      true ->
        handle_event("item-action", params, socket)
    end
  end

  def handle_event(
        "item-action",
        %{"operator_id" => id, "flag" => flag, "direction" => direction, "reason" => reason},
        socket
      ) do
    operator = socket.assigns.current_user

    with {:ok, target, permission, direction} <- target(socket, id, flag, direction),
         {:ok, _target} <-
           Permissions.set(target, permission, direction, String.trim(reason), operator) do
      verb = if direction == :grant, do: "Granted", else: "Revoked"

      {:noreply,
       socket
       |> assign(dialog: nil)
       |> put_flash(:info, "#{verb} #{permission.label} for #{target.email}.")
       |> load()}
    else
      :error ->
        {:noreply, put_flash(socket, :error, "That permission change is not available.")}

      {:error, error} ->
        message = "The change was refused: #{Format.error(error)}"

        {:noreply,
         socket
         |> update(:dialog, &(&1 && %{&1 | error: message}))
         |> put_flash(:error, message)}
    end
  end

  def handle_event("item-action", _params, socket), do: {:noreply, socket}

  defp target(socket, id, flag, direction) do
    with %{} = permission <- Permissions.fetch(flag),
         %Operator{} = operator <- Enum.find(socket.assigns.operators, &(&1.id == id)),
         {:ok, direction} <- direction(direction) do
      {:ok, operator, permission, direction}
    else
      _missing -> :error
    end
  end

  defp direction("grant"), do: {:ok, :grant}
  defp direction("revoke"), do: {:ok, :revoke}
  defp direction(_other), do: :error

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
      <div id="operator-permissions" class="space-y-6">
        <.link navigate={~p"/operators"} class="link link-hover text-sm text-base-content/70">
          <.icon name="hero-arrow-left" class="size-4" /> Operators
        </.link>
        <.page_header title="Operator permissions" class="space-y-1">
          <p class="text-sm text-base-content/70">
            An operator who holds a permission may grant or revoke it. Each change asks why, needs
            a fresh code from your authenticator, and is kept in the audit log.
          </p>
        </.page_header>

        <.card title="Permissions">
          <dl class="space-y-1 text-sm">
            <div :for={permission <- @permissions} data-permission={permission.flag}>
              <dt class="inline font-semibold">{permission.label}:</dt>
              <dd class="inline text-base-content/70">{permission.description}</dd>
            </div>
          </dl>
        </.card>

        <.card :if={@dialog} id="permission-dialog">
          <h2 class="card-title">
            {if @dialog.direction == :grant, do: "Grant", else: "Revoke"} {@dialog.permission.label}
            <span class="font-normal">for {@dialog.operator.email}</span>
          </h2>
          <form
            phx-auto-recover="ignore"
            id="permission-form"
            phx-submit="permission"
            class="space-y-3"
          >
            <input type="hidden" name="operator_id" value={@dialog.operator.id} />
            <input type="hidden" name="flag" value={@dialog.permission.flag} />
            <input type="hidden" name="direction" value={@dialog.direction} />
            <.input name="reason" value="" type="textarea" label="Reason (required): why" />
            <p :if={@dialog.error} id="permission-error" class="text-error">{@dialog.error}</p>
            <div class="flex gap-2">
              <button type="submit" class="btn btn-primary">Confirm</button>
              <button type="button" class="btn" phx-click="cancel">Cancel</button>
            </div>
          </form>
        </.card>

        <table id="permissions" class="table table-sm">
          <thead>
            <tr>
              <th>Operator</th>
              <th :for={permission <- @permissions}>{permission.label}</th>
            </tr>
          </thead>
          <tbody>
            <tr :for={operator <- @operators} id={"operator-#{operator.id}"}>
              <td>
                {operator.email}
                <span :if={operator.disabled_at} class="badge badge-ghost">disabled</span>
              </td>
              <td :for={permission <- @permissions} data-flag={permission.flag}>
                <span :if={Permissions.held?(operator, permission)} class="badge badge-success">
                  granted
                </span>
                <span :if={!Permissions.held?(operator, permission)} class="badge badge-ghost">
                  not granted
                </span>
                <button
                  :if={Permissions.held?(@current_user, permission)}
                  type="button"
                  class="btn btn-xs ml-2"
                  phx-click="open"
                  phx-value-operator_id={operator.id}
                  phx-value-flag={permission.flag}
                  phx-value-direction={
                    if Permissions.held?(operator, permission), do: "revoke", else: "grant"
                  }
                  data-action={
                    if Permissions.held?(operator, permission), do: "revoke", else: "grant"
                  }
                >
                  {if Permissions.held?(operator, permission), do: "Revoke", else: "Grant"}
                </button>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </Layouts.admin>
    """
  end
end
