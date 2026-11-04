defmodule LagrangeAdminWeb.CustomerOrigins do
  @moduledoc """
  Where the admin loads what the customer app serves: a template page's live
  preview from the gallery origin, and a recorded poster from Studio's.

  ⚠️ A captured template runs its page scripts, so a preview is never served
  from the admin origin, where it would run with the operator's cookie.

  Read at run time from the config of the customer endpoints the mounting
  endpoint names (`LagrangeAdminKit.Endpoint`), since the admin does not depend
  on the customer app.
  """
  @moduledoc tier: :public
  alias LagrangeWebKit.Origin

  @doc "The gallery origin, `scheme://host[:port]`, or `nil` when none is configured."
  @spec gallery() :: String.t() | nil
  def gallery, do: origin(:gallery)

  @doc "Studio's origin, which serves the recorded pictures, or `nil`."
  @spec studio() :: String.t() | nil
  def studio, do: origin(:studio)

  @doc "A template page's live preview on the gallery origin, or `nil`."
  @spec document_url(String.t(), String.t()) :: String.t() | nil
  def document_url(digest, path) do
    case gallery() do
      nil -> nil
      origin -> origin <> "/t/" <> digest <> "?" <> URI.encode_query(page: path)
    end
  end

  @doc """
  A capture's adapted page on the gallery origin, framed beside its source at
  review, or `nil`.
  """
  @spec adaptation_url(String.t() | nil) :: String.t() | nil
  def adaptation_url(nil), do: nil

  def adaptation_url(digest) do
    case gallery() do
      nil -> nil
      origin -> origin <> "/t/" <> digest
    end
  end

  @doc "A recorded poster under `slug` and `digest`, on Studio's origin, or `nil`."
  @spec poster_url(String.t(), String.t()) :: String.t() | nil
  def poster_url(slug, digest) do
    case studio() do
      nil -> nil
      origin -> "#{origin}/gallery/previews/#{slug}/#{digest}/poster.webp"
    end
  end

  defp origin(name) do
    {app, endpoint} = LagrangeAdminWeb.endpoint().customer_endpoint(name)

    app
    |> Lagrange.Config.get_env(endpoint, [])
    |> Origin.of_config()
    |> Origin.without_default_port()
  end
end
