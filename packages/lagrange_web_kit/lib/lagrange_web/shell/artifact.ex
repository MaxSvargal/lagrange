defmodule LagrangeWeb.Shell.Artifact do
  @moduledoc """
  One artifact of a run (`web-shell/FR-402`, `web-shell/FR-408`): the pane
  registered for its type draws it, else the shell's viewer for its media type,
  else a row carrying its type.
  """
  @moduledoc tier: :internal
  use Phoenix.Component

  alias LagrangeWeb.Shell.Pane
  alias LagrangeWeb.Shell.Panes
  alias LagrangeWeb.Shell.Viewers

  attr :artifact, :map,
    required: true,
    doc:
      "`%{id, type, stage_id}`, and for a viewer `media_type` with `src` (asset route) or `text`"

  attr :panes, Panes, default: %Panes{}

  def artifact(assigns) do
    case Panes.artifact(assigns.panes, assigns.artifact.type) do
      nil ->
        case Viewers.for(Map.get(assigns.artifact, :media_type)) do
          nil -> placeholder(assigns)
          viewer -> Viewers.draw(viewer, assigns)
        end

      module ->
        Pane.draw(module, assigns)
    end
  end

  attr :artifact, :map, required: true

  defp placeholder(assigns) do
    Pane.missing("artifact type", assigns.artifact.type)

    ~H"""
    <div data-part="artifact" data-type={@artifact.type} data-artifact={@artifact.id}></div>
    """
  end
end
