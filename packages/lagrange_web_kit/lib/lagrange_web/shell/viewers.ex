defmodule LagrangeWeb.Shell.Viewers do
  @moduledoc """
  The shell's viewers for standard media (`web-shell/FR-408`): `for/1` picks one
  by media type, exact types before families, and `draw/2` renders it inside
  a wrapper carrying `data-viewer` when markers are on (`web-shell/FR-406`).
  """
  @moduledoc tier: :internal
  use Phoenix.Component

  alias LagrangeWeb.Shell.Viewers.Image
  alias LagrangeWeb.Shell.Viewers.Json
  alias LagrangeWeb.Shell.Viewers.Media
  alias LagrangeWeb.Shell.Viewers.Text

  @exact %{
    "application/json" => {"json", &Json.render/1},
    "text/markdown" => {"markdown", &Text.markdown/1}
  }
  @families [
    {"image/", {"image", &Image.render/1}},
    {"video/", {"video", &Media.video/1}},
    {"audio/", {"audio", &Media.audio/1}},
    {"text/", {"text", &Text.plain/1}}
  ]

  @markers Application.compile_env(:lagrange_web_kit, :pane_markers, false)

  @doc "`{name, render}` for a media type, or `nil` when no viewer draws it."
  @spec for(String.t() | nil) :: {String.t(), (map() -> Phoenix.LiveView.Rendered.t())} | nil
  def for(media_type) when is_binary(media_type) do
    type = media_type |> String.split(";", parts: 2) |> hd() |> String.trim() |> String.downcase()

    Map.get(@exact, type) ||
      Enum.find_value(@families, fn {prefix, viewer} ->
        String.starts_with?(type, prefix) && viewer
      end)
  end

  def for(_media_type), do: nil

  @doc "The viewer's output for `assigns`, inside `data-viewer` when markers are on."
  @spec draw({String.t(), (map() -> Phoenix.LiveView.Rendered.t())}, map()) ::
          Phoenix.LiveView.Rendered.t()
  if @markers do
    def draw({name, render}, assigns), do: marked(%{viewer: name, drawn: render.(assigns)})

    attr :viewer, :string, required: true
    attr :drawn, :any, required: true

    defp marked(assigns) do
      ~H"""
      <div data-viewer={@viewer} class="contents">{@drawn}</div>
      """
    end
  else
    def draw({_name, render}, assigns), do: render.(assigns)
  end
end
