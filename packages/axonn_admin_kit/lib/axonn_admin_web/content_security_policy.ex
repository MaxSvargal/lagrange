defmodule AxonnAdminWeb.ContentSecurityPolicy do
  @moduledoc """
  The admin's `content-security-policy` (`admin-console/FR-013`), which the
  endpoint's `AxonnWebKit.SecurityHeaders` sets on every response. Scripts
  load only from the admin origin and the admin cannot be framed. Only the
  gallery origin may be framed, for template previews.
  """
  @moduledoc tier: :internal
  alias AxonnAdminWeb.CustomerOrigins
  alias AxonnWebKit.CSP

  @spec policy() :: String.t()
  def policy do
    endpoint = AxonnAdminWeb.endpoint()

    CSP.policy([
      {"default-src", ["'self'"]},
      {"script-src", ["'self'"]},
      {"style-src", ["'self'", "'unsafe-inline'"]},
      {"img-src", ["'self'", "data:", CustomerOrigins.studio()]},
      {"connect-src", ["'self'", CSP.socket_source(endpoint.url())]},
      {"frame-src", [if(live_reload?(endpoint), do: "'self'"), CustomerOrigins.gallery()]},
      {"frame-ancestors", []},
      {"base-uri", []},
      # Edit in studio posts here and is redirected to Studio's handoff
      # (`operators/FR-011`); a browser holds that redirect to this list.
      {"form-action", ["'self'", CustomerOrigins.studio()]}
    ])
  end

  # Dev only: `Phoenix.LiveReloader` injects an iframe at
  # `/phoenix/live_reload/frame` on the admin origin, so code reloading adds
  # `'self'`.
  defp live_reload?(endpoint),
    do: endpoint.otp_app() |> Axonn.Config.get_env(endpoint, []) |> Keyword.get(:code_reloader, false)
end
