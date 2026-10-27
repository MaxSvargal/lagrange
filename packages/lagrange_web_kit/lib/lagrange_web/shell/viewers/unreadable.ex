defmodule LagrangeWeb.Shell.Viewers.Unreadable do
  @moduledoc "What a viewer draws when the artifact's bytes cannot be read (`web-shell/FR-408`)."
  @moduledoc tier: :internal
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  attr :artifact, :map, required: true

  def unreadable(assigns) do
    ~H"""
    <p
      data-part="artifact"
      data-type={@artifact.type}
      data-artifact={@artifact.id}
      data-state="unreadable"
      class="text-muted-foreground"
    >
      {dgettext("vocabulary", "This file could not be read.")}
    </p>
    """
  end
end
