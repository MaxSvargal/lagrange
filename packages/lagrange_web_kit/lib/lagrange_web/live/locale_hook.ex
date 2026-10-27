defmodule LagrangeWeb.Live.LocaleHook do
  @moduledoc """
  Carries the reader's language into a LiveView process (`accounts/FR-010`,
  `studio/FR-189`), and changes it.

  Gettext's locale is per process, and a LiveView's connected mount runs in a
  fresh one that `LagrangeWeb.Plugs.Locale` never touched -- so without this hook
  the dead render would be Russian and the live one would snap back to the
  default the moment the socket connected.

  ## Which wins

  The same rule as the plug. A signed-in person's stored `locale` is read off
  `current_user`, which is why this hook is mounted **after**
  `LagrangeWeb.LiveUserAuth` in every `live_session` that has it: before, there
  is no person yet, and a person who chose Russian would be rendered in their
  browser's language. A visitor has no stored language, and a connected mount
  has no request headers, so their language is the one the plug resolved and
  left in the session.

  The order is asserted against the compiled route table by
  `LocaleHookTest`, not argued here.

  ## Changing it

  `"set_locale"` is handled here, for every LiveView this hook is mounted on,
  so the account menu's control works wherever the menu is drawn. It stores
  the choice on the person and re-mounts the same address with
  `push_navigate/2` -- no page load, the person stays where they are.

  ⚠️ Re-mounted, not re-assigned: `gettext/1` reads no assign, so change
  tracking would never re-send translated text.

  The re-mount also rebuilds the scope, so a later run records the new
  language.
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.Hooks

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
        # `parse/1` is total over the closed set, so a session value the plug
        # did not write -- a cookie from before this hook, a tampered one --
        # still resolves rather than reaching `String.to_atom/1`.
        _ -> LocalePlug.parse(session[LocalePlug.session_key()])
      end

    Gettext.put_locale(LagrangeWeb.Gettext, Atom.to_string(locale))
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

      # No person to store it on, or a value outside the closed set: the
      # control is drawn for neither, so this is a crafted event, not a person.
      _ ->
        {:halt, socket}
    end
  end

  defp switch(_event, _params, socket), do: {:cont, socket}

  defp chosen(value), do: Enum.find(Locale.values(), &(Atom.to_string(&1) == value))
end
