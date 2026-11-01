defmodule Mix.Tasks.LagrangeSite.RefreshFontCatalog do
  use Boundary, classify_to: LagrangeFonts
  @shortdoc "Regenerates the embedded catalog of hostable font families"

  @moduledoc """
  Fetches Fontsource's family list and rewrites the catalog
  `LagrangeFonts.FontCatalog` embeds at compile time.

      mix lagrange_site.refresh_font_catalog

  Commit and review the file like any generated artifact.
  """
  use Mix.Task

  alias LagrangeFonts.FontCatalog

  @impl Mix.Task
  def run(_args) do
    {:ok, _started} = Application.ensure_all_started(:req)

    case Req.get(FontCatalog.source(), retry: false, receive_timeout: 30_000) do
      {:ok, %{status: 200, body: fonts}} when is_list(fonts) and fonts != [] ->
        File.write!(FontCatalog.path(), FontCatalog.render(fonts))

        Mix.shell().info(
          "font catalog -- #{length(fonts)} families read, written to #{FontCatalog.path()}"
        )

      {:ok, response} ->
        Mix.raise(
          "font catalog -- #{FontCatalog.source()} answered #{response.status}; the catalog was not changed"
        )

      {:error, reason} ->
        Mix.raise(
          "font catalog -- #{FontCatalog.source()} could not be reached (#{inspect(reason)}); the catalog was not changed"
        )
    end
  end
end
