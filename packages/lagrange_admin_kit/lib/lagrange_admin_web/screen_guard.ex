defmodule LagrangeAdminWeb.ScreenGuard do
  @moduledoc """
  The runtime half of `LagrangeAdminWeb.LiveResource`, mounted on every admin
  screen as `on_mount {LagrangeAdminWeb.ScreenGuard, :guard}`:

    * It refuses crafted `"delete"`, `"bulk-delete"` and unoffered
      `"item-action"` events with a flash; nothing is destroyed.
    * It refuses a list's page-size, filter-preset, filter and search events
      that carry a value the list cannot use (`admin-console/FR-054`); the
      library would raise on them and take the page down.
    * A sensitive item action asks for a step-up on click
      (`LagrangeAdminWeb.StepUp`), then retries.
    * It records every show page of a tenant's record, and the audit log's list
      and pages, as the operator's read (`operators/FR-020`), so a screen
      cannot forget to.
  """
  @moduledoc tier: :public

  require Logger

  alias Lagrange.Operators.{Audit, Operator}
  alias Lagrange.Tenancy.Tenant
  alias LagrangeAdminWeb.StepUp

  @list_events ["select-page-size", "filter-preset-selected", "change-filter", "index-search"]
  @unusable "That request could not be understood. The list is as it was."

  @not_available "That action is not available in the admin."

  @doc "The flash a refused event leaves."
  def not_available, do: @not_available

  @doc """
  `on_mount {LagrangeAdminWeb.ScreenGuard, :guard}`: refuses the crafted events
  in the moduledoc, on any admin screen.
  """
  def on_mount(:guard, _params, _session, socket) do
    {:cont,
     socket
     |> Phoenix.LiveView.attach_hook(:refuse_crafted, :handle_event, &guard/3)
     |> Phoenix.LiveView.attach_hook(:record_read, :handle_params, &record_read/3)}
  end

  defp record_read(_params, uri, socket) do
    with true <- Phoenix.LiveView.connected?(socket),
         %{current_user: %Operator{} = operator} <- socket.assigns,
         {:ok, tenant_id} <- read(socket.assigns),
         {:error, _reason} <- Audit.record_read(operator, URI.parse(uri).path, tenant_id) do
      Logger.warning("an operator's page read could not be recorded")
    end

    {:cont, socket}
  end

  defp read(%{live_action: action, live_resource: LagrangeAdminWeb.AuditLive})
       when action in [:index, :show],
       do: {:ok, nil}

  defp read(%{live_action: :show, live_resource: _screen, item: %{} = item}) do
    case read_tenant(item) do
      tenant_id when is_binary(tenant_id) -> {:ok, tenant_id}
      nil -> :none
    end
  end

  defp read(_assigns), do: :none

  defp read_tenant(%Tenant{id: id}), do: id
  defp read_tenant(%{tenant_id: tenant_id}) when is_binary(tenant_id), do: tenant_id

  defp read_tenant(%{tenant_id: %Ash.NotLoaded{}} = item) do
    case Ash.load(item, [:tenant_id], authorize?: false) do
      {:ok, %{tenant_id: tenant_id}} when is_binary(tenant_id) -> tenant_id
      _unreadable -> nil
    end
  end

  defp read_tenant(_item), do: nil

  defp guard(event, _params, socket) when event in ["delete", "bulk-delete"],
    do: refuse(socket)

  defp guard(event, params, %{assigns: %{live_resource: screen}} = socket)
       when event in @list_events and is_atom(screen) and not is_nil(screen) do
    if usable?(event, params, socket),
      do: {:cont, socket},
      else: refuse_unusable(socket, event)
  end

  defp guard("item-action", %{"action-key" => key} = params, socket) do
    cond do
      not offered?(socket, key) ->
        refuse(socket)

      not offered_on_row?(socket, key, params) ->
        refuse(socket)

      needs_step_up?(socket, key) ->
        {:halt, ask_step_up(socket, "item-action", params)}

      true ->
        {:cont, socket}
    end
  end

  defp guard(
         "admin:step-up",
         %{"totp_code" => code},
         %{assigns: %{step_up: %{} = step_up}} = socket
       ) do
    case Lagrange.Operators.confirm_second_factor(socket.assigns.current_user, code) do
      {:ok, operator} -> {:halt, stepped_up(socket, operator, step_up)}
      {:error, reason} -> {:halt, step_up_error(socket, step_up, refusal(reason))}
    end
  end

  defp guard("admin:step-up-passkey", _params, %{assigns: %{step_up: %{} = step_up}} = socket) do
    case Lagrange.Operators.passkey_step_up_options(socket.assigns.current_user) do
      {:ok, options} ->
        {:halt,
         socket
         |> step_up_error(step_up, nil)
         |> Phoenix.LiveView.push_event("admin:passkey-get", options)}

      {:error, _unavailable} ->
        {:halt, step_up_error(socket, step_up, "Passkeys are not available on this deployment.")}
    end
  end

  defp guard(
         "admin:step-up-passkey-done",
         %{"challengeId" => challenge_id, "credential" => credential},
         %{assigns: %{step_up: %{} = step_up}} = socket
       )
       when is_binary(challenge_id) and is_map(credential) do
    case Lagrange.Operators.confirm_second_factor(
           socket.assigns.current_user,
           {:passkey, challenge_id, credential}
         ) do
      {:ok, operator} -> {:halt, stepped_up(socket, operator, step_up)}
      {:error, reason} -> {:halt, step_up_error(socket, step_up, passkey_refusal(reason))}
    end
  end

  defp guard(
         "admin:step-up-passkey-failed",
         _params,
         %{assigns: %{step_up: %{} = step_up}} = socket
       ),
       do: {:halt, step_up_error(socket, step_up, "No passkey was used. Try again.")}

  defp guard("admin:step-up-cancel", _params, socket),
    do: {:halt, Phoenix.Component.assign(socket, :step_up, nil)}

  defp guard("admin:" <> _step_up, _params, socket), do: {:halt, socket}

  defp guard(_event, _params, socket), do: {:cont, socket}

  @doc """
  Opens the step-up prompt; once confirmed, `event` is sent to the screen
  again with `params`. The prompt offers the operator's passkey when they hold
  one, and the code field when they have a TOTP secret.
  """
  @spec ask_step_up(Phoenix.LiveView.Socket.t(), String.t(), map()) :: Phoenix.LiveView.Socket.t()
  def ask_step_up(socket, event, params) do
    operator = socket.assigns.current_user

    Phoenix.Component.assign(socket, :step_up, %{
      event: event,
      params: params,
      error: nil,
      passkey?: Lagrange.Operators.has_passkey?(operator),
      code?: not is_nil(operator.totp_secret)
    })
  end

  defp stepped_up(socket, operator, step_up) do
    socket =
      socket
      |> Phoenix.Component.assign(current_user: operator, step_up: nil)
      |> Phoenix.LiveView.push_event("admin:stepped-up", %{token: StepUp.token(operator)})

    # The retry goes to the screen itself: this hook already let it through.
    {:noreply, socket} = socket.view.handle_event(step_up.event, step_up.params, socket)
    socket
  end

  defp step_up_error(socket, step_up, error),
    do: Phoenix.Component.assign(socket, :step_up, %{step_up | error: error})

  defp needs_step_up?(%{assigns: %{item_actions: actions} = assigns} = socket, key) do
    action = Enum.find(actions, fn {name, _action} -> Atom.to_string(name) == key end)

    StepUp.sensitive?(socket.assigns.live_resource, action) and
      not StepUp.fresh?(assigns[:current_user])
  end

  defp offered?(%{assigns: %{item_actions: actions}}, key) when is_list(actions),
    do: Enum.any?(actions, fn {name, _action} -> Atom.to_string(name) == key end)

  defp offered?(_socket, _key), do: false

  # A row the page does not hold is left to Backpex, which finds no item.
  defp offered_on_row?(%{assigns: %{live_resource: screen}} = socket, key, params) do
    case row(socket, params) do
      %{} = item ->
        not function_exported?(screen, :offer?, 2) or
          screen.offer?(String.to_existing_atom(key), item)

      nil ->
        true
    end
  end

  defp offered_on_row?(_socket, _key, _params), do: true

  defp row(%{assigns: %{live_resource: screen, items: items}}, %{"item-id" => id})
       when is_list(items) do
    Enum.find(
      items,
      &(to_string(Backpex.LiveResource.primary_value(&1, screen)) == to_string(id))
    )
  end

  defp row(%{assigns: %{item: %{} = item}}, params) when not is_map_key(params, "item-id"),
    do: item

  defp row(_socket, _params), do: nil

  defp refuse(socket),
    do: {:halt, Phoenix.LiveView.put_flash(socket, :error, @not_available)}

  # The values the library's handlers would raise on: a page size that is not
  # a whole number, a preset or filter the list does not hold (`admin-console/FR-054`).
  defp usable?("select-page-size", %{"select_per_page" => %{"value" => value}}, _socket)
       when is_binary(value),
       do: match?({_number, ""}, Integer.parse(value))

  defp usable?("index-search", %{"index_search" => %{"value" => value}}, _socket)
       when is_binary(value),
       do: true

  defp usable?("change-filter", params, _socket),
    do: is_nil(params["filters"]) or is_map(params["filters"])

  defp usable?(
         "filter-preset-selected",
         %{"field" => field, "preset-index" => index},
         %{assigns: %{filters: filters}}
       )
       when is_binary(field) and is_binary(index) and (is_list(filters) or is_map(filters)) do
    with {position, ""} when position >= 0 <- Integer.parse(index),
         {_name, config} <- Enum.find(filters, fn {name, _config} -> to_string(name) == field end),
         [_ | _] = presets <- get_in(config, [:presets]) do
      position < length(presets)
    else
      _unusable -> false
    end
  end

  defp usable?(_event, _params, _socket), do: false

  defp refuse_unusable(socket, event) do
    operator = socket.assigns[:current_user]
    id = if is_map(operator), do: Map.get(operator, :id)

    Logger.warning(
      "an admin list refused an event it could not use: #{event} from operator #{id}"
    )

    {:halt, Phoenix.LiveView.put_flash(socket, :error, @unusable)}
  end

  # Five wrong codes, here or at sign-in, lock the operator.
  defp refusal(:locked), do: "Too many wrong codes. Wait 15 minutes, then try again."
  defp refusal(_invalid), do: "That code is not valid."

  defp passkey_refusal(:locked), do: refusal(:locked)
  defp passkey_refusal(_invalid), do: "That passkey could not confirm it is you."
end
