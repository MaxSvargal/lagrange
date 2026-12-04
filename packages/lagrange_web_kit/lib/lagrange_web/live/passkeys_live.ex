defmodule LagrangeWeb.Live.PasskeysLive do
  @moduledoc """
  The Passkeys dialog at `/account/passkeys` (`accounts/FR-029`): list, add over the socket, rename and
  confirmed remove of the signed-in person's passkeys. A ceremony that fails
  or is cancelled leaves the list as it was and says so in `#passkeys-status`.
  Its back link is the studio address given as `return_to` (`web-shell/FR-439`).
  """
  @moduledoc tier: :public
  use LagrangeWeb, :live_view

  import LagrangeWeb.Shell.UI.Button
  import LagrangeWeb.Shell.UI.Input

  alias Lagrange.Accounts
  alias LagrangeWeb.Passkeys
  alias LagrangeWeb.Shell.Draft
  alias LagrangeWeb.Shell.Live.Drafts

  defmodule Backend do
    @moduledoc false
    @behaviour LagrangeWeb.Passkeys.Backend

    @impl true
    def list(user), do: Accounts.my_passkeys!(actor: user)

    @impl true
    def registration(user, exclude), do: Accounts.passkey_registration(user, exclude)

    @impl true
    def register(user, challenge_id, credential),
      do: Accounts.register_passkey(challenge_id, credential, actor: user)

    @impl true
    def rename(user, passkey, name), do: Accounts.rename_passkey(passkey, name, actor: user)

    @impl true
    def remove(user, passkey), do: Accounts.remove_passkey(passkey, actor: user)
  end

  @impl true
  def mount(params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, gettext("Passkeys"))
     |> assign(:return_to, studio_path(params["return_to"]))
     |> Passkeys.mount(Backend)}
  end

  @doc """
  `return_to` when it is an address under `/workspace/studio` on this site,
  else `/workspace/studio`.
  """
  @spec studio_path(term()) :: String.t()
  def studio_path(return_to) when is_binary(return_to) do
    case URI.parse(return_to) do
      %URI{scheme: nil, host: nil, path: "/workspace/studio"} -> return_to
      _elsewhere -> ~p"/workspace/studio"
    end
  end

  def studio_path(_none), do: ~p"/workspace/studio"

  @impl true
  def handle_event("rename", params, socket) do
    {:noreply, socket} = Passkeys.handle_event("rename", params, socket, Backend)

    case socket.assigns.status do
      {:renamed, _name} ->
        {:noreply, Drafts.clear(socket, Draft.form("passkey-name", params["id"]))}

      _refused ->
        {:noreply, socket}
    end
  end

  def handle_event(event, params, socket),
    do: Passkeys.handle_event(event, params, socket, Backend)

  defp words(nil), do: nil
  defp words(:unavailable), do: gettext("Passkeys are not available on this site right now.")
  defp words(:not_added), do: gettext("That passkey could not be added. Nothing changed.")
  defp words({:added, name}), do: gettext("Added %{name}.", name: name)
  defp words({:renamed, name}), do: gettext("Renamed to %{name}.", name: name)
  defp words(:not_renamed), do: gettext("That name could not be saved.")
  defp words({:removed, name}), do: gettext("Removed %{name}.", name: name)
  defp words({:not_removed, _error}), do: gettext("That passkey could not be removed.")
  defp words({:failed, name}), do: failure(name)

  defp failure(name) when name in ["NotAllowedError", "AbortError"],
    do: gettext("No passkey was added: the prompt was closed.")

  defp failure("InvalidStateError"),
    do: gettext("No passkey was added: this device already has one here.")

  defp failure("NotSupportedError"),
    do: gettext("No passkey was added: this browser cannot create one.")

  defp failure(_name), do: gettext("No passkey was added: the browser could not finish.")

  defp date(nil), do: gettext("never")
  defp date(at), do: Calendar.strftime(at, "%-d %b %Y")

  @impl true
  def render(assigns) do
    ~H"""
    <div class="grid min-h-dvh place-items-start justify-center bg-background p-4 text-foreground">
      <section
        id="passkeys-dialog"
        phx-hook=".PasskeyCreate"
        aria-labelledby="passkeys-title"
        class="mt-12 flex w-full max-w-lg flex-col gap-ax-200 rounded-lg border border-border bg-card p-ax-300"
      >
        <header class="flex items-center justify-between gap-ax-100">
          <h1 id="passkeys-title" class="text-lg font-semibold">{gettext("Passkeys")}</h1>
          <.link navigate={@return_to} class="text-sm underline underline-offset-4">
            {gettext("Back to the studio")}
          </.link>
        </header>

        <p class="text-sm text-muted-foreground">
          {gettext("A passkey signs you in from the email field, without a password.")}
        </p>

        <p :if={@passkeys == []} id="passkeys-empty" class="text-sm text-muted-foreground">
          {gettext("You have no passkeys yet.")}
        </p>

        <ul :if={@passkeys != []} id="passkeys-list" class="flex flex-col divide-y divide-border">
          <li
            :for={passkey <- @passkeys}
            id={"passkey-#{passkey.id}"}
            data-passkey-id={passkey.id}
            class="flex flex-col gap-ax-75 py-ax-100"
          >
            <div class="flex items-center justify-between gap-ax-100">
              <span data-part="passkey-name" class="truncate font-medium">{passkey.name}</span>
              <.button
                type="button"
                variant="ghost"
                size="sm"
                phx-click="remove"
                phx-value-id={passkey.id}
              >
                {gettext("Remove")}
              </.button>
            </div>
            <p class="text-xs text-muted-foreground">
              {gettext("Added %{added} · last used %{used}",
                added: date(passkey.inserted_at),
                used: date(passkey.last_used_at)
              )}
            </p>
            <form
              id={"passkey-rename-#{passkey.id}"}
              phx-submit="rename"
              phx-value-id={passkey.id}
              class="flex items-center gap-ax-75"
            >
              <.input
                id={"passkey-rename-#{passkey.id}-name"}
                name="name"
                value={passkey.name}
                {Draft.field(Draft.form("passkey-name", passkey.id), passkey.name)}
                size="sm"
                maxlength="64"
                aria-label={gettext("Name")}
              />
              <.button type="submit" variant="outline" size="sm">{gettext("Rename")}</.button>
            </form>
          </li>
        </ul>

        <div
          :if={@confirming}
          id="passkey-remove-confirm"
          role="alertdialog"
          aria-labelledby="passkey-remove-question"
          class="flex flex-col gap-ax-100 rounded-md border border-border p-ax-150"
        >
          <p id="passkey-remove-question" class="text-sm">
            {gettext("Remove %{name}? It will no longer sign you in.", name: @confirming.name)}
          </p>
          <div class="flex gap-ax-75">
            <.button
              type="button"
              variant="destructive"
              size="sm"
              phx-click="confirm_remove"
              phx-value-id={@confirming.id}
            >
              {gettext("Remove %{name}", name: @confirming.name)}
            </.button>
            <.button type="button" variant="ghost" size="sm" phx-click="cancel_remove">
              {gettext("Keep it")}
            </.button>
          </div>
        </div>

        <div class="flex flex-col gap-ax-75">
          <.button id="passkeys-add" type="button" phx-click="add" disabled={not @can_add?}>
            {gettext("Add a passkey")}
          </.button>
          <p :if={not @can_add?} id="passkeys-unsupported" class="text-sm text-muted-foreground">
            {gettext(
              "This browser cannot create passkeys. You can still rename and remove them here."
            )}
          </p>
          <p id="passkeys-status" role="status" class="min-h-5 text-sm">{words(@status)}</p>
        </div>
      </section>

      <script :type={Phoenix.LiveView.ColocatedHook} name=".PasskeyCreate">
        import hook from "lagrange_web_kit/js/passkey/create.js";
        export default hook;
      </script>
    </div>
    """
  end
end
