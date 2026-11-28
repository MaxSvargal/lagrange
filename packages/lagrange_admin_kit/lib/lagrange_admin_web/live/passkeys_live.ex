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
  alias LagrangeWeb.Passkeys

  defmodule Backend do
    @moduledoc false
    @behaviour LagrangeWeb.Passkeys.Backend

    @impl true
    def list(operator), do: Lagrange.Operators.my_operator_passkeys!(actor: operator)

    @impl true
    def registration(operator, exclude),
      do: Lagrange.Operators.passkey_registration(operator, exclude)

    @impl true
    def register(operator, challenge_id, credential),
      do: Lagrange.Operators.register_operator_passkey(challenge_id, credential, actor: operator)

    @impl true
    def rename(operator, passkey, name),
      do: Lagrange.Operators.rename_operator_passkey(passkey, name, actor: operator)

    @impl true
    def remove(operator, passkey) do
      case Lagrange.Operators.remove_operator_passkey(passkey, actor: operator) do
        :ok ->
          :ok

        {:error, error} ->
          {:error, if(last_way_in?(error), do: {:last_way_in, passkey.name}, else: error)}
      end
    end

    defp last_way_in?(error) do
      error
      |> Ash.Error.to_error_class()
      |> Map.get(:errors, [])
      |> Enum.any?(&(Map.get(&1, :message) == "is the operator's only way to sign in"))
    end
  end

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Passkeys")
     |> Passkeys.mount(Backend)}
  end

  @impl true
  def handle_event("add", params, socket) do
    if StepUp.fresh?(socket.assigns.current_user),
      do: Passkeys.handle_event("add", params, socket, Backend),
      else: {:noreply, ScreenGuard.ask_step_up(socket, "add", params)}
  end

  def handle_event("confirm_remove", %{"id" => id} = params, socket) do
    cond do
      is_nil(Passkeys.find(socket, id)) ->
        {:noreply,
         socket
         |> assign(:confirming, nil)
         |> assign(:passkeys, Backend.list(socket.assigns.current_user))}

      not StepUp.fresh?(socket.assigns.current_user) ->
        {:noreply, ScreenGuard.ask_step_up(socket, "confirm_remove", params)}

      true ->
        Passkeys.handle_event("confirm_remove", params, socket, Backend)
    end
  end

  def handle_event(event, params, socket),
    do: Passkeys.handle_event(event, params, socket, Backend)

  defp words(nil), do: nil
  defp words(:unavailable), do: "Passkeys are not available on this deployment."
  defp words(:not_added), do: "That passkey could not be added. Nothing changed."
  defp words({:added, name}), do: "Added #{name}."
  defp words({:renamed, name}), do: "Renamed to #{name}."
  defp words(:not_renamed), do: "That name could not be saved."
  defp words({:removed, name}), do: "Removed #{name}."

  defp words({:not_removed, {:last_way_in, name}}),
    do: "#{name} is your only way to sign in, so it stays. Add another passkey first."

  defp words({:not_removed, _error}), do: "That passkey could not be removed."

  defp words({:failed, browser_error}), do: failure(browser_error)

  defp failure(name) when name in ["NotAllowedError", "AbortError"],
    do: "No passkey was added: the prompt was closed."

  defp failure("InvalidStateError"),
    do: "No passkey was added: this device already has one here."

  defp failure("NotSupportedError"),
    do: "No passkey was added: this browser cannot create one."

  defp failure(_name), do: "No passkey was added: the browser could not finish."

  defp date(nil), do: "never"
  defp date(at), do: Calendar.strftime(at, "%-d %b %Y")

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.admin_page
      socket={@socket}
      flash={@flash}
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
          <p id="operator-passkeys-status" role="status" class="min-h-5 text-sm">{words(@status)}</p>
        </div>

        <script :type={Phoenix.LiveView.ColocatedHook} name=".PasskeyCreate">
          import hook from "lagrange_web_kit/js/passkey/create.js";
          export default hook;
        </script>
      </section>
    </Layouts.admin_page>
    """
  end
end
