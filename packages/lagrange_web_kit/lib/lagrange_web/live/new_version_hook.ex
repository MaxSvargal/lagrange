defmodule LagrangeWeb.Live.NewVersionHook do
  @moduledoc """
  Offers a reload when a page reconnects to a release whose browser assets
  differ from the ones it loaded (`deployment/FR-070`): pushes
  `lagrange:new-version`, which the product's `app/new_version.js` shows as a
  notice, and never reloads the page itself.
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.Hooks

  import Phoenix.LiveView, only: [connected?: 1, push_event: 3, static_changed?: 1]

  use Gettext, backend: LagrangeWeb.Gettext

  def on_mount(:default, _params, _session, socket) do
    if connected?(socket) and static_changed?(socket) do
      {:cont,
       push_event(socket, "lagrange:new-version", %{
         text: gettext("A new version is ready."),
         action: gettext("Reload")
       })}
    else
      {:cont, socket}
    end
  end
end
