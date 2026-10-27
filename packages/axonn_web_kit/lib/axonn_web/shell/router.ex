defmodule AxonnWeb.Shell.Router do
  @moduledoc """
  The shell's router facade (`platform/FR-062`): `shell_pipelines/1` defines
  the browser, sign-in and tenant pipelines from the kit's plugs, so a
  product's router names no plug module.

      use AshAuthentication.Phoenix.Router
      import AxonnWeb.Shell.Router
      shell_pipelines otp_app: :axonn_platform

  Pipelines: `:browser` (`:browser_session` then `:browser_user`, split for a
  product plug between them), `:require_member` (a signed-in person),
  `:tenant` (the person's bound organization and its scope),
  `:identity_throttle` (in front of the sign-in strategy routes) and
  `:passkey_offer`. `:load_from_session` comes from
  `AshAuthentication.Phoenix.Router`.
  """

  defmacro shell_pipelines(opts) do
    otp_app = Keyword.fetch!(opts, :otp_app)

    quote do
      pipeline :browser do
        plug :browser_session
        plug :browser_user
      end

      pipeline :browser_session do
        plug :accepts, ["html"]
        plug :fetch_session
        plug AxonnWeb.Plugs.UnchangedSession
        plug :fetch_live_flash
        plug :put_root_layout, html: {AxonnWeb.Layouts, :root}
        plug :protect_from_forgery
        plug :put_secure_browser_headers
      end

      pipeline :browser_user do
        plug :load_from_session, otp_app: unquote(otp_app)
        plug AxonnWeb.Plugs.Locale
        plug AxonnWeb.Auth.Throttle, :recall
      end

      pipeline :require_member do
        plug AxonnWeb.Plugs.RequireUser
      end

      pipeline :tenant do
        plug AxonnWeb.Plugs.BindOrganization
        plug AxonnWeb.Plugs.LoadScope
      end

      pipeline :identity_throttle do
        plug AxonnWeb.Auth.Throttle
      end

      pipeline :passkey_offer do
        plug AxonnWeb.Plugs.TakePasskeyOffer
      end
    end
  end
end
