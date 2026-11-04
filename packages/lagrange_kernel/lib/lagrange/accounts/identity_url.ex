defmodule Lagrange.Accounts.IdentityUrl do
  @moduledoc """
  Builds the absolute URLs identity emails carry.

  Not `url(~p"...")`: identity resources live in `:lagrange_kernel`, which has
  no Phoenix endpoint and must not depend on a web app. The base URL is
  configuration, read at send time so a release can set it without a rebuild.

  It raises rather than defaulting: a password-reset link carries a
  credential-bearing token, and a silent default would mail working links to
  the wrong host. Dev and test configs set a value, so only a release can
  reach the raise.
  """
  @moduledoc tier: :public

  @doc false
  @spec base_url() :: String.t()
  def base_url do
    configured() ||
      raise """
      `config :lagrange_kernel, :identity_base_url` is not set.

      Identity emails (password reset, email confirmation) embed an absolute
      URL, and `:lagrange_kernel` has no Phoenix endpoint to derive one from --
      it must not depend on a web app (see this module's moduledoc).

      Set `LAGRANGE_BASE_URL`, which `Lagrange.Product.Runtime.config/2` reads in
      `config/runtime.exs`.
      """
  end

  @doc false
  @spec admin_default() :: String.t() | nil
  def admin_default do
    case URI.parse(configured() || "") do
      %URI{host: host} when host not in [nil, ""] -> "https://admin." <> host
      _no_host -> nil
    end
  end

  defp configured do
    case Lagrange.Config.get_env(:lagrange_kernel, :identity_base_url) do
      url when is_binary(url) and url != "" -> String.trim_trailing(url, "/")
      _missing -> nil
    end
  end

  @doc """
  An absolute URL for `path`, which must already be percent-encoded and
  start with `/`.
  """
  @spec absolute(String.t()) :: String.t()
  def absolute("/" <> _rest = path), do: base_url() <> path
end
