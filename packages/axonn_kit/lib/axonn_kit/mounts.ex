defmodule AxonnKit.Mounts do
  @moduledoc """
  Places each built operation's form on its page when nothing there submits
  it yet (`design/FR-360`).
  """

  alias AxonnKit.Forms
  alias AxonnKit.Naming

  @toggle ~r/<(form|input)\b[^>]*data-generated="toggle"[^>]*>/

  @doc """
  The text to append to each page template, keyed by its path, and the
  operations whose page has no template in `sources`.

  `sources` holds the application's web sources by path.
  """
  @spec additions(%{String.t() => String.t()}, String.t() | module(), [map()]) ::
          {%{String.t() => String.t()}, [map()]}
  def additions(sources, app, operations) do
    web = web(app)
    dir = "lib/#{Macro.underscore(web)}"
    pages = Map.reject(sources, fn {path, _source} -> String.contains?(path, "/forms/") end)

    {mountable, unmounted} =
      operations
      |> Enum.reject(&mounted?(pages, web, &1))
      |> Enum.split_with(&Map.has_key?(sources, template(dir, &1)))

    additions =
      mountable
      |> Enum.group_by(&template(dir, &1))
      |> Map.new(fn {path, built} ->
        {path, Enum.map_join(built, &("\n" <> Forms.call(web, &1, listed?(pages, &1)) <> "\n"))}
      end)

    {additions, unmounted}
  end

  @doc "The page template an operation's form belongs in."
  def template(dir, operation),
    do: "#{dir}/controllers/page_html/#{Naming.page_slug(operation.page)}.html.heex"

  @doc """
  Whether a page source already submits `operation` or calls its form. A
  click submits a delete or a toggle; a toggle (`data-generated="toggle"`)
  mounts no other update.
  """
  def mounted?(pages, web, operation) do
    marks = [
      "#{inspect(Forms.module(web, operation))}.form",
      ~s(phx-submit="#{operation.slug}"),
      ~s(action="#{Naming.operation_path(operation.slug)}")
    ]

    Enum.any?(pages, fn {_path, source} ->
      cond do
        Forms.toggle?(operation) or operation.kind == :delete ->
          String.contains?(source, [~s(phx-click="#{operation.slug}") | marks])

        true ->
          String.contains?(String.replace(source, @toggle, ""), marks)
      end
    end)
  end

  defp listed?(pages, operation),
    do: Enum.any?(pages, fn {_path, source} -> source =~ "<- @#{operation.table}" end)

  defp web(app) when is_atom(app), do: app
  defp web(app), do: Naming.names(app).web
end
