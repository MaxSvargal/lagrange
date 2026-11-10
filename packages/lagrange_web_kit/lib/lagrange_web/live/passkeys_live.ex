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
  alias LagrangeWeb.Shell.Draft
  alias LagrangeWeb.Shell.Live.Drafts

  @impl true
  def mount(params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, gettext("Passkeys"))
     |> assign(:return_to, studio_path(params["return_to"]))
     |> assign(:status, nil)
     |> assign(:can_add?, true)
     |> assign(:confirming, nil)
     |> load()}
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

  defp load(socket) do
    assign(socket, :passkeys, Accounts.my_passkeys!(actor: socket.assigns.current_user))
  end

  defp find(socket, id), do: Enum.find(socket.assigns.passkeys, &(&1.id == id))

  @impl true
  def handle_event("add", _params, socket) do
    exclude = Enum.map(socket.assigns.passkeys, & &1.credential_id)

    case Accounts.passkey_registration(socket.assigns.current_user, exclude) do
      {:ok, options} ->
        {:noreply, socket |> assign(:status, nil) |> push_event("passkey:create", options)}

      {:error, _reason} ->
        {:noreply,
         assign(socket, :status, gettext("Passkeys are not available on this site right now."))}
    end
  end

  def handle_event(
        "passkey:created",
        %{"challengeId" => challenge_id, "credential" => credential},
        socket
      )
      when is_map(credential) do
    case Accounts.register_passkey(challenge_id, credential, actor: socket.assigns.current_user) do
      {:ok, passkey} ->
        {:noreply,
         socket |> load() |> assign(:status, gettext("Added %{name}.", name: passkey.name))}

      {:error, _error} ->
        {:noreply,
         assign(socket, :status, gettext("That passkey could not be added. Nothing changed."))}
    end
  end

  def handle_event("passkey:created", _params, socket) do
    {:noreply,
     assign(socket, :status, gettext("That passkey could not be added. Nothing changed."))}
  end

  def handle_event("passkey:failed", params, socket) do
    {:noreply, assign(socket, :status, failure(params["name"]))}
  end

  def handle_event("passkey:unsupported", _params, socket) do
    {:noreply, assign(socket, :can_add?, false)}
  end

  def handle_event("rename", %{"id" => id, "name" => name}, socket) do
    with %{} = passkey <- find(socket, id),
         {:ok, renamed} <-
           Accounts.rename_passkey(passkey, name, actor: socket.assigns.current_user) do
      {:noreply,
       socket
       |> load()
       |> Drafts.clear(Draft.form("passkey-name", id))
       |> assign(:status, gettext("Renamed to %{name}.", name: renamed.name))}
    else
      _refused -> {:noreply, assign(socket, :status, gettext("That name could not be saved."))}
    end
  end

  def handle_event("remove", %{"id" => id}, socket) do
    {:noreply, assign(socket, :confirming, find(socket, id))}
  end

  def handle_event("cancel_remove", _params, socket) do
    {:noreply, assign(socket, :confirming, nil)}
  end

  def handle_event("confirm_remove", %{"id" => id}, socket) do
    with %{} = passkey <- find(socket, id),
         :ok <- Accounts.remove_passkey(passkey, actor: socket.assigns.current_user) do
      {:noreply,
       socket
       |> assign(:confirming, nil)
       |> load()
       |> assign(:status, gettext("Removed %{name}.", name: passkey.name))}
    else
      _refused ->
        {:noreply,
         socket
         |> assign(:confirming, nil)
         |> load()
         |> assign(:status, gettext("That passkey could not be removed."))}
    end
  end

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
          <p id="passkeys-status" role="status" class="min-h-5 text-sm">{@status}</p>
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
