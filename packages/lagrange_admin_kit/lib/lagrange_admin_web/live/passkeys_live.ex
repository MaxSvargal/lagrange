defmodule LagrangeAdminWeb.PasskeysLive do
  @moduledoc """
  `/passkeys`: the signed-in operator's own passkeys (`operators/FR-014`).
  Lists, renames, adds over the socket and removes after a
  confirmation. Adding and removing ask for a step-up first when the last one
  is older than 10 minutes; the resource's policy refuses them otherwise.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  alias LagrangeAdminWeb.ScreenGuard
  alias LagrangeAdminWeb.StepUp

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(page_title: "Passkeys", status: nil, can_add?: true, confirming: nil)
     |> load()}
  end

  defp load(socket) do
    assign(
      socket,
      :passkeys,
      Lagrange.Operators.my_operator_passkeys!(actor: socket.assigns.current_user)
    )
  end

  defp find(socket, id), do: Enum.find(socket.assigns.passkeys, &(&1.id == id))

  @impl true
  def handle_event("add", params, socket) do
    if StepUp.fresh?(socket.assigns.current_user) do
      exclude = Enum.map(socket.assigns.passkeys, & &1.credential_id)

      case Lagrange.Operators.passkey_registration(socket.assigns.current_user, exclude) do
        {:ok, options} ->
          {:noreply, socket |> assign(:status, nil) |> push_event("passkey:create", options)}

        {:error, _reason} ->
          {:noreply, assign(socket, :status, "Passkeys are not available on this deployment.")}
      end
    else
      {:noreply, ScreenGuard.ask_step_up(socket, "add", params)}
    end
  end

  def handle_event(
        "passkey:created",
        %{"challengeId" => challenge_id, "credential" => credential},
        socket
      )
      when is_map(credential) do
    case Lagrange.Operators.register_operator_passkey(challenge_id, credential,
           actor: socket.assigns.current_user
         ) do
      {:ok, passkey} ->
        {:noreply, socket |> load() |> assign(:status, "Added #{passkey.name}.")}

      {:error, _error} ->
        {:noreply, assign(socket, :status, "That passkey could not be added. Nothing changed.")}
    end
  end

  def handle_event("passkey:created", _params, socket),
    do: {:noreply, assign(socket, :status, "That passkey could not be added. Nothing changed.")}

  def handle_event("passkey:failed", _params, socket),
    do:
      {:noreply,
       assign(socket, :status, "No passkey was added. Try again, or use another device.")}

  def handle_event("passkey:unsupported", _params, socket),
    do: {:noreply, assign(socket, :can_add?, false)}

  def handle_event("rename", %{"id" => id, "name" => name}, socket) do
    with %{} = passkey <- find(socket, id),
         {:ok, renamed} <-
           Lagrange.Operators.rename_operator_passkey(passkey, name,
             actor: socket.assigns.current_user
           ) do
      {:noreply, socket |> load() |> assign(:status, "Renamed to #{renamed.name}.")}
    else
      _refused -> {:noreply, assign(socket, :status, "That name could not be saved.")}
    end
  end

  def handle_event("remove", %{"id" => id}, socket),
    do: {:noreply, assign(socket, :confirming, find(socket, id))}

  def handle_event("cancel_remove", _params, socket),
    do: {:noreply, assign(socket, :confirming, nil)}

  def handle_event("confirm_remove", %{"id" => id} = params, socket) do
    cond do
      is_nil(find(socket, id)) ->
        {:noreply, socket |> assign(:confirming, nil) |> load()}

      not StepUp.fresh?(socket.assigns.current_user) ->
        {:noreply, ScreenGuard.ask_step_up(socket, "confirm_remove", params)}

      true ->
        remove(socket, find(socket, id))
    end
  end

  defp remove(socket, passkey) do
    status =
      case Lagrange.Operators.remove_operator_passkey(passkey, actor: socket.assigns.current_user) do
        :ok ->
          "Removed #{passkey.name}."

        {:error, error} ->
          if last_way_in?(error),
            do:
              "#{passkey.name} is your only way to sign in, so it stays. Add another passkey first.",
            else: "That passkey could not be removed."
      end

    {:noreply, socket |> assign(:confirming, nil) |> load() |> assign(:status, status)}
  end

  defp last_way_in?(error) do
    error
    |> Ash.Error.to_error_class()
    |> Map.get(:errors, [])
    |> Enum.any?(&(Map.get(&1, :message) == "is the operator's only way to sign in"))
  end

  defp date(nil), do: "never"
  defp date(at), do: Calendar.strftime(at, "%-d %b %Y")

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
      <section id="operator-passkeys" phx-hook=".PasskeyCreate" class="max-w-xl space-y-6">
        <.page_header title="Passkeys" class="space-y-1">
          <p class="text-sm text-base-content/70">
            A passkey signs you in from the email field. Adding or removing one asks you to confirm it is you first.
          </p>
        </.page_header>

        <p :if={@passkeys == []} id="operator-passkeys-empty" class="text-sm text-base-content/70">
          You have no passkeys yet.
        </p>

        <ul :if={@passkeys != []} id="operator-passkeys-list" class="divide-y divide-base-300">
          <li
            :for={passkey <- @passkeys}
            id={"operator-passkey-#{passkey.id}"}
            data-passkey-id={passkey.id}
            class="space-y-2 py-3"
          >
            <div class="flex items-center justify-between gap-2">
              <span data-part="passkey-name" class="truncate font-medium">{passkey.name}</span>
              <button
                type="button"
                class="btn btn-ghost btn-sm"
                phx-click="remove"
                phx-value-id={passkey.id}
              >
                Remove
              </button>
            </div>
            <p class="text-xs text-base-content/60">
              Added {date(passkey.inserted_at)} · last used {date(passkey.last_used_at)}
            </p>
            <form
              phx-auto-recover="ignore"
              id={"operator-passkey-rename-#{passkey.id}"}
              phx-submit="rename"
              phx-value-id={passkey.id}
              class="flex items-center gap-2"
            >
              <input
                type="text"
                name="name"
                value={passkey.name}
                maxlength="64"
                aria-label="Name"
                class="input input-sm flex-1"
              />
              <button type="submit" class="btn btn-outline btn-sm">Rename</button>
            </form>
          </li>
        </ul>

        <div
          :if={@confirming}
          id="operator-passkey-remove-confirm"
          role="alertdialog"
          aria-labelledby="operator-passkey-remove-question"
          class="space-y-3 rounded-box border border-base-300 p-4"
        >
          <p id="operator-passkey-remove-question" class="text-sm">
            Remove {@confirming.name}? It will no longer sign you in.
          </p>
          <div class="flex gap-2">
            <button
              type="button"
              class="btn btn-error btn-sm"
              phx-click="confirm_remove"
              phx-value-id={@confirming.id}
            >
              Remove {@confirming.name}
            </button>
            <button type="button" class="btn btn-ghost btn-sm" phx-click="cancel_remove">
              Keep it
            </button>
          </div>
        </div>

        <div class="space-y-2">
          <button
            id="operator-passkeys-add"
            type="button"
            class="btn btn-primary"
            phx-click="add"
            disabled={not @can_add?}
          >
            Add a passkey
          </button>
          <p
            :if={not @can_add?}
            id="operator-passkeys-unsupported"
            class="text-sm text-base-content/70"
          >
            This browser cannot create passkeys. You can still rename and remove them here.
          </p>
          <p id="operator-passkeys-status" role="status" class="min-h-5 text-sm">{@status}</p>
        </div>

        <script :type={Phoenix.LiveView.ColocatedHook} name=".PasskeyCreate">
          import hook from "lagrange_web_kit/js/passkey/create.js";
          export default hook;
        </script>
      </section>
    </Layouts.admin>
    """
  end
end
