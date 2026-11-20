defmodule LagrangeWeb.Plugs.BackgroundAnswer do
  @moduledoc """
  The answer a form submitted in the background gets.

  `app.js` posts a `data-background-submit` form with `fetch`, which follows
  redirects on its own and returns nothing the script can act on. So a request
  flagged with `header/0` gets JSON in place of the redirect:

    * `{"to": location}` -- the redirect's destination, or
    * `{"error": message}` -- when the redirect carried an `:error` flash.

  The rewrite is a `before_send`, so controllers keep writing a flash and a
  redirect, and a request without JavaScript is unchanged.

  `fetch_flash/2` persists a flash only for a 3xx, and this answer is a 200. An
  `:error` flash is the answer and is not kept; any other flash is written to
  the session here, so the page the script goes to next shows it.
  """
  @moduledoc tier: :public
  @behaviour Plug

  import Plug.Conn

  @header "x-background-submit"
  @document_header "x-lagrange-document"

  @doc "The request header `app.js` sets on a background submit."
  def header, do: @header

  @doc "The request header carrying the posting document's id."
  def document_header, do: @document_header

  @doc """
  The id of the document that posted, when it sent a valid one. Not the visit:
  a tab opened from another copies its `sessionStorage`, while a document id is
  made per page load.
  """
  @spec document(Plug.Conn.t()) :: {:ok, String.t()} | :error
  def document(conn) do
    with [document | _] <- get_req_header(conn, @document_header),
         {:ok, document} <- Ecto.UUID.cast(document) do
      {:ok, document}
    else
      _none -> :error
    end
  end

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, _opts) do
    if get_req_header(conn, @header) == [] do
      conn
    else
      register_before_send(conn, &answer/1)
    end
  end

  defp answer(%Plug.Conn{status: status} = conn) when status in 300..308 do
    [to | _] = get_resp_header(conn, "location")
    flash = Map.get(conn.assigns, :flash, %{})

    {body, conn} =
      case Phoenix.Flash.get(flash, :error) do
        nil -> {%{to: to}, keep_flash(conn, flash)}
        message -> {%{error: String.trim(message)}, assign(conn, :flash, %{})}
      end

    %{
      conn
      | status: 200,
        resp_body: Phoenix.json_library().encode_to_iodata!(body)
    }
    |> delete_resp_header("location")
    |> put_resp_content_type("application/json")
  end

  defp answer(conn), do: conn

  defp keep_flash(conn, flash) when map_size(flash) == 0, do: conn

  defp keep_flash(conn, flash) do
    conn
    |> put_session("phoenix_flash", flash)
    |> assign(:flash, %{})
  end
end
