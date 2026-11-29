defmodule LagrangeWeb.Live.PasskeyOffer do
  @moduledoc """
  The post-sign-in passkey offer: an `on_mount`
  hook that owns the notice's state and events, and the notice itself.
  Declining stops it for 90 days; a cancelled ceremony hides it for this
  page only. After a confirmation the offer is native (`web-shell/FR-437`):
  no notice, only the browser's own prompt, and every outcome ends it quietly.
  """
  @moduledoc tier: :public
  use LagrangeWeb, :html

  import Phoenix.LiveView
  import LagrangeWeb.Shell.UI.Button

  require Logger

  alias Lagrange.Accounts

  @dismiss_after_ms 4_000

  @doc "Carries the flag `LagrangeWeb.Plugs.TakePasskeyOffer` took into the LiveView session."
  def session(conn) do
    %{
      "offer_passkey" =>
        conn.private[:passkey_offer] in [true, "native"] && conn.private[:passkey_offer]
    }
  end

  def on_mount(:default, _params, session, socket) do
    offer =
      if session["offer_passkey"] in [true, "native"] and
           eligible?(socket.assigns[:current_user]),
         do: %{status: nil, added?: false, native?: session["offer_passkey"] == "native"}

    socket =
      socket
      |> assign(:passkey_offer, offer)
      |> attach_hook(:passkey_offer, :handle_event, &handle_event/3)
      |> attach_hook(:passkey_offer_dismiss, :handle_info, &handle_info/2)

    {:cont, socket}
  end

  defp eligible?(%Accounts.User{} = user) do
    with {:ok, _rp} <- Lagrange.Passkeys.relying_party(:studio),
         {:ok, %{passkey_offer?: true}} <- Ash.load(user, :passkey_offer?, actor: user) do
      true
    else
      _no -> false
    end
  end

  defp eligible?(_none), do: false

  defp handle_event("decline_passkey_offer", _params, socket) do
    user = socket.assigns.current_user

    case Accounts.decline_passkey_offer(user, actor: user) do
      {:ok, _user} ->
        :ok

      {:error, error} ->
        Logger.warning("passkey offer decline not stored: #{Exception.message(error)}")
    end

    {:halt, assign(socket, :passkey_offer, nil)}
  end

  defp handle_event("passkey_offer_add", _params, socket) do
    case Accounts.passkey_registration(socket.assigns.current_user) do
      {:ok, options} ->
        {:halt, socket |> status(nil) |> push_event("passkey_offer:create", options)}

      {:error, _reason} ->
        {:halt, status(socket, gettext("Passkeys are not available right now."))}
    end
  end

  defp handle_event(
         "passkey_offer:created",
         %{"challengeId" => challenge_id, "credential" => credential},
         socket
       )
       when is_map(credential) do
    case Accounts.register_passkey(challenge_id, credential, actor: socket.assigns.current_user) do
      {:ok, _passkey} when socket.assigns.passkey_offer.native? ->
        {:halt, assign(socket, :passkey_offer, nil)}

      {:ok, _passkey} ->
        Process.send_after(self(), :dismiss_passkey_offer, @dismiss_after_ms)

        {:halt,
         socket
         |> status(gettext("Passkey added. Next time, pick it from the email field."))
         |> update(:passkey_offer, &(&1 && %{&1 | added?: true}))}

      {:error, _error} when socket.assigns.passkey_offer.native? ->
        {:halt, assign(socket, :passkey_offer, nil)}

      {:error, _error} ->
        {:halt,
         status(
           socket,
           gettext("That passkey could not be added. You can try again from Passkeys.")
         )}
    end
  end

  defp handle_event(event, _params, socket)
       when event in [
              "passkey_offer:created",
              "passkey_offer:failed",
              "passkey_offer:unsupported"
            ],
       do: {:halt, assign(socket, :passkey_offer, nil)}

  defp handle_event(_event, _params, socket), do: {:cont, socket}

  defp handle_info(:dismiss_passkey_offer, socket),
    do: {:halt, assign(socket, :passkey_offer, nil)}

  defp handle_info(_message, socket), do: {:cont, socket}

  defp status(%{assigns: %{passkey_offer: %{native?: true}}} = socket, _text),
    do: assign(socket, :passkey_offer, nil)

  defp status(%{assigns: %{passkey_offer: %{} = offer}} = socket, text),
    do: assign(socket, :passkey_offer, %{offer | status: text})

  defp status(socket, _text), do: socket

  @doc "The notice, in the page's flow so it never covers the composer."
  attr :offer, :map, default: nil

  def notice(assigns) do
    ~H"""
    <section
      :if={@offer}
      id="passkey-offer"
      phx-hook=".PasskeyOffer"
      data-mode={@offer.native? && "native"}
      hidden={@offer.native?}
      aria-labelledby={not @offer.native? && "passkey-offer-title"}
      class="mx-ax-300 mt-ax-100 flex shrink-0 flex-wrap items-center gap-ax-100 rounded-md border border-border bg-card px-ax-150 py-ax-100 text-sm"
    >
      <p :if={not @offer.native?} class="min-w-0 flex-1">
        <span id="passkey-offer-title" class="font-medium">{gettext("Add a passkey?")}</span>
        {@offer.status || gettext("Sign in from the email field, without a password.")}
      </p>
      <div :if={not @offer.native? and not @offer.added?} class="flex gap-ax-75">
        <.button id="passkey-offer-add" type="button" size="sm" phx-click="passkey_offer_add">
          {gettext("Add a passkey")}
        </.button>
        <.button
          id="passkey-offer-decline"
          type="button"
          variant="ghost"
          size="sm"
          phx-click="decline_passkey_offer"
        >
          {gettext("Not now")}
        </.button>
      </div>
      <script :type={Phoenix.LiveView.ColocatedHook} name=".PasskeyOffer">
        import hook from "lagrange_web_kit/js/passkey/offer.js";
        export default hook;
      </script>
    </section>
    """
  end
end
