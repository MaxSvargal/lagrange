defmodule Lagrange.Accounts.IdentityUrl do
  @moduledoc """
  Builds the absolute URLs identity emails carry.

  Not `url(~p"...")`: identity resources live in `:lagrange_platform`, which has
  no Phoenix endpoint and must not depend on a web app. The base URL is
  configuration, read at send time so a release can set it without a rebuild.

  It raises rather than defaulting: a password-reset link carries a
  credential-bearing token, and a silent default would mail working links to
  the wrong host. Dev and test configs set a value, so only a release can
  reach the raise.
  """

  @doc """
  The configured base URL, without a trailing slash.

  Raises when unset.
  """
  @spec base_url() :: String.t()
  def base_url do
    case Lagrange.Config.get_env(:lagrange_platform, :identity_base_url) do
      url when is_binary(url) and url != "" ->
        String.trim_trailing(url, "/")

      _missing ->
        raise """
        `config :lagrange_platform, :identity_base_url` is not set.

        Identity emails (password reset, email confirmation) embed an absolute
        URL, and `:lagrange_platform` has no Phoenix endpoint to derive one from --
        it must not depend on a web app (see this module's moduledoc).

        Set it in `config/runtime.exs` from the environment, e.g.

            config :lagrange_platform,
              identity_base_url:
                System.get_env("IDENTITY_BASE_URL") ||
                  raise("Missing environment variable `IDENTITY_BASE_URL`!")
        """
    end
  end

  @doc """
  An absolute URL for `path`, which must already be percent-encoded and
  start with `/`.
  """
  @spec absolute(String.t()) :: String.t()
  def absolute("/" <> _rest = path), do: base_url() <> path
end
