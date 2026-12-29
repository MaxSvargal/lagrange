defmodule LagrangeWeb.Live.LocaleHook do
  @moduledoc """
  Carries the reader's language into a LiveView process (`accounts/FR-010`), and changes it.

  Gettext's locale is per process, and a connected mount runs in one
  `LagrangeWeb.Plugs.Locale` never touched. A signed-in person's stored
  `locale` is read off `current_user`, so this hook is mounted after
  `LagrangeWeb.LiveUserAuth` (asserted by `LocaleHookTest`); a visitor's
  language is the one the plug left in the session.

  `"set_locale"` is handled here for every LiveView it is mounted on: it stores
  the choice on the person and re-mounts the address with `push_navigate/2`,
  which also rebuilds the scope.

  ⚠️ Re-mounted, not re-assigned: `gettext/1` reads no assign, so change
  tracking would never re-send translated text.
  """
  @moduledoc tier: :internal, facade: "LagrangeWeb.Hooks"

  require Logger

  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [attach_hook: 4, push_navigate: 2, put_flash: 3]

  use Gettext, backend: LagrangeWeb.Gettext

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Locale
  alias LagrangeWeb.Plugs.Locale, as: LocalePlug

  def on_mount(:default, _params, session, socket) do
    locale =
      case socket.assigns[:current_user] do
        %{locale: locale} when is_atom(locale) and not is_nil(locale) -> locale
        _ -> LocalePlug.parse(session[LocalePlug.session_key()])
      end

    Gettext.put_locale(Atom.to_string(locale))
    Locale.put_current(locale)

    {:cont,
     socket
     |> assign(:locale, locale)
     |> assign(:locales, Locale.values())
     |> attach_hook(:locale_address, :handle_params, &remember_address/3)
     |> attach_hook(:locale_switch, :handle_event, &switch/3)}
  end

  defp remember_address(_params, uri, socket) do
    %URI{path: path, query: query} = URI.parse(uri)
    {:cont, assign(socket, :locale_address, if(query, do: path <> "?" <> query, else: path))}
  end

  defp switch("set_locale", %{"locale" => value}, socket) do
    with %{} = user <- socket.assigns[:current_user],
         locale when not is_nil(locale) <- chosen(value),
         {:ok, _user} <- Accounts.change_locale(user, locale, actor: user) do
      {:halt, push_navigate(socket, to: socket.assigns[:locale_address] || "/")}
    else
      {:error, error} ->
        Logger.warning("the language could not be stored: #{inspect(error)}")
        {:halt, put_flash(socket, :error, gettext("Your language could not be saved."))}

      _ ->
        {:halt, socket}
    end
  end

  defp switch(_event, _params, socket), do: {:cont, socket}

  defp chosen(value) do
    case Locale.match(value) do
      {:ok, locale} -> locale
      :error -> nil
    end
  end
end
