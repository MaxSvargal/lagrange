defmodule LagrangeWeb.AssetController do
  @moduledoc """
  Serves one asset's bytes to a signed-in person (`assets/FR-005`,
  `assets/FR-008`).

  ## The authorisation is the read, not a check before it

  The asset is loaded through `Lagrange.Assets` **with the request's scope**, so
  the resource's own policy is what decides, on this request. There is no
  second check here to keep in step with the first, and no reference handed to
  the browser that outlives the decision.

  ⚠️ No presigned URLs: one keeps working after the reader's permission is
  withdrawn, and it tells the browser the store's address.

  ## ⚠️ Not yours and not there are the same answer

  `assets/FR-005/S1`. Every failure below -- another tenant's id, a `:reserved`
  row, a well-formed id that names nothing, an id that is not a UUID -- leaves
  by the same `404` with the same body. A `403` for "exists but is not yours"
  is a membership oracle: it answers, for any id, whether that asset exists
  somewhere on the platform.

  ## ⚠️ The headers are the mitigation, and there is nothing behind them

  These bytes came from a person, and they are served from the origin that
  carries the session cookie. What stops them acting as part of the
  platform is three headers and one refusal, all of them here, in the
  endpoint's `LagrangeWebKit.SecurityHeaders` or in `Lagrange.Storage.Content`:

    * `Content-Type` from the **derived** media type. Never the filename's,
      never the request's, never the store's -- the store echoes back what it
      was given, and what it was given is only correct if this path is.
    * `X-Content-Type-Options: nosniff`, so a reader does not re-decide.
    * `Content-Disposition: attachment` for everything outside the
      render-inline set, so a PDF or a text file is downloaded rather than
      rendered in place.

  SVG is not in the accepted set at all, which is why the inline set can exist.

  ## Ranges

  `assets/FR-018`: one `Range` is answered `206` with that range only,
  streamed from the store; a range past the end is `416`. Every answer is
  streamed, so an object of any size is served without holding it.
  """
  @moduledoc tier: :public
  use LagrangeWeb, :controller

  alias Lagrange.Assets
  alias Lagrange.Storage.Content
  alias Lagrange.Storage.Objects
  alias LagrangeWebKit.Download
  alias LagrangeWeb.Validator

  # ⚠️ A deliberate subset of `Lagrange.Storage.Content.accepted/0`: safe to store
  # is not safe to render inline. PDF (a scripting host) and text (invites
  # trust) are accepted but downloaded.
  @render_inline ["image/png", "image/jpeg", "image/gif", "image/webp", "image/avif"]

  def show(conn, %{"id" => id}) do
    scope = conn.assigns.scope

    case fetch(id, scope) do
      {:ok, asset} -> send_asset(conn, asset)
      _ -> not_found(conn)
    end
  end

  @doc "A design document asset's poster, the tenant's own only."
  def poster(conn, %{"id" => id}) do
    with {:ok, %{state: :stored, poster_key: key} = asset} when is_binary(key) <-
           Assets.get_asset(id, scope: conn.assigns.scope),
         {:ok, %{body: body}} <- Objects.get(key) do
      conn
      |> put_resp_content_type("image/webp")
      |> cache_headers(~s("#{asset.id}-poster"))
      |> send_resp(200, body)
    else
      _ -> not_found(conn)
    end
  end

  @doc """
  Sends one admitted asset's bytes under this route's headers, `304` when the
  request already holds them (`assets/FR-010`), or the `404`.

  Shared with the product's `FrameAssetController`, so the frame origin's copy of
  a template's image carries the same validator, cache policy, derived type,
  `nosniff` and disposition as this one.
  """
  @spec send_asset(Plug.Conn.t(), Assets.Asset.t()) :: Plug.Conn.t()
  def send_asset(conn, asset) do
    etag = ~s("#{asset.id}")

    if Validator.fresh?(conn, etag) do
      conn |> cache_headers(etag) |> send_resp(304, "")
    else
      send_bytes(conn, asset, etag)
    end
  end

  defp send_bytes(conn, asset, etag) do
    conn =
      conn
      |> put_resp_content_type(asset.media_type)
      |> put_resp_header("content-disposition", Download.disposition(kind(asset), asset.filename))
      |> cache_headers(etag)

    with {:ok, size} <- byte_size_of(asset),
         {:ok, sent} <-
           Download.send_stream(conn, etag, size, &Objects.stream_to(asset.key, &1, &2)) do
      sent
    else
      _error -> not_found(conn)
    end
  end

  defp byte_size_of(%{byte_size: size}) when is_integer(size), do: {:ok, size}

  defp byte_size_of(%{key: key}) do
    with {:ok, %{byte_size: size}} <- Objects.head(key), do: {:ok, size}
  end

  defp cache_headers(conn, etag) do
    conn
    |> put_resp_header("cache-control", "private, no-cache")
    |> put_resp_header("etag", etag)
  end

  # ⚠️ `:stored` is checked here, not in the read policy: an operator must
  # still find a `:reserved` row (a failed upload's residue), so only the byte
  # route refuses it.
  #
  # When the caller's tenant holds no such asset, the second read is the
  # product's configured linked reader (`assets/FR-022`), if any, and the third
  # a published staff library asset (`assets/FR-020`): same scope, `:stored`
  # only, same `404`.
  defp fetch(id, scope) do
    case Assets.get_asset(id, scope: scope) do
      {:ok, %{state: :stored} = asset} -> {:ok, asset}
      _ -> linked(id, scope)
    end
  end

  defp linked(id, scope) do
    with {mod, fun} <-
           Keyword.get(Lagrange.Config.get_env(:lagrange_web_kit, __MODULE__, []), :linked),
         {:ok, %{state: :stored} = asset} <- apply(mod, fun, [id, [scope: scope]]) do
      {:ok, asset}
    else
      _ -> published(id, scope)
    end
  end

  defp published(id, scope) do
    case Assets.read_stored_asset(id, scope: scope) do
      {:ok, %{state: :stored} = asset} -> {:ok, asset}
      _ -> :error
    end
  end

  defp kind(%{media_type: media_type}),
    do: if(media_type in @render_inline, do: :inline, else: :attachment)

  @doc """
  One body and one status for every refusal. `text/plain` because the HTML
  error view would render a page, and this route serves files.
  """
  @spec not_found(Plug.Conn.t()) :: Plug.Conn.t()
  def not_found(conn) do
    conn
    |> put_resp_content_type("text/plain")
    |> send_resp(404, "Not found.")
  end

  @doc """
  The media types this route renders in place rather than offering as a file.

  Exported so `assets/FR-008/S2`'s oracle and the Studio name the set from here
  rather than each keeping a copy that can drift from it. Every member is in
  `Lagrange.Storage.Content.accepted/0`; the reverse does not hold, and that
  asymmetry is the requirement.
  """
  @spec render_inline() :: [String.t()]
  def render_inline, do: @render_inline

  @doc false
  # Guards the subset claim above at compile-time distance: a media type added
  # to `@render_inline` that the platform will not even store is a typo, and
  # this is where it is caught rather than in a browser.
  @spec inline_set_is_accepted?() :: boolean()
  def inline_set_is_accepted?, do: Enum.all?(@render_inline, &(&1 in Content.accepted()))
end
