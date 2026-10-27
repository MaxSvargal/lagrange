defmodule LagrangeGen.PageController do
  @moduledoc """
  `<App>Web.PageController` for a web app's first `plain` page: it serves
  each page from `PageData` and answers a posted form with a redirect back
  to the page it came from (`design/FR-369`).
  """

  @doc "The controller of `web`, serving no page yet."
  def source(web) do
    """
    defmodule #{inspect(web)}.PageController do
      use #{inspect(web)}, :controller

      alias #{inspect(web)}.Operations
      alias #{inspect(web)}.PageData

      @paths %{}

      defp page(conn, page) do
        conn
        |> merge_assigns(Map.to_list(PageData.load(page, get_session(conn, :visitor_id))))
        |> refill()
      end

      defp refill(conn) do
        with %{"operation" => name, "errors" => errors, "values" => values} <-
               Phoenix.Flash.get(conn.assigns.flash, :form),
             {:ok, operation} <- Operations.operation(name) do
          merge_assigns(conn, errors: %{operation => errors}, values: %{operation => values})
        else
          _nothing_refused -> conn
        end
      end

      defp submitted(conn, operation, params) do
        case Operations.submit(operation, params, get_session(conn, :visitor_id)) do
          :ok ->
            redirect(conn, to: back_to(params))

          {:refused, messages} ->
            conn
            |> put_flash(:form, %{
              "operation" => Atom.to_string(operation),
              "errors" => messages,
              "values" => Operations.values(params)
            })
            |> redirect(to: back_to(params))
        end
      end

      defp back_to(params),
        do: Map.get(@paths, params["_page"]) || record_page(params["_page"]) || "/"

      defp record_page(page) when is_binary(page),
        do: if(page =~ ~r|\\A/[a-z0-9_]+/[0-9a-f-]{36}\\z|, do: page)

      defp record_page(_page), do: nil
    end
    """
  end
end
