defmodule LagrangeWeb.Shell.Viewers.Image do
  @moduledoc "The image viewer (`web-shell/FR-408`): the image at its own size, linked to the full-size view."
  @moduledoc tier: :internal
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  import LagrangeWeb.Shell.Viewers.Unreadable, only: [unreadable: 1]

  attr :artifact, :map, required: true

  def render(%{artifact: %{src: src}} = assigns) when is_binary(src) do
    ~H"""
    <a
      href={@artifact.src}
      target="_blank"
      rel="noopener"
      data-part="artifact"
      data-type={@artifact.type}
      data-artifact={@artifact.id}
      aria-label={dgettext("vocabulary", "View full size")}
    >
      <img src={@artifact.src} alt={Map.get(@artifact, :name, "")} class="h-auto max-w-full" />
    </a>
    """
  end

  def render(assigns), do: unreadable(assigns)
end
