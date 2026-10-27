defmodule LagrangeWeb.Shell.Viewers.Media do
  @moduledoc "The video and audio viewers (`web-shell/FR-408`): native controls, metadata only until played, no autoplay."
  @moduledoc tier: :internal
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  import LagrangeWeb.Shell.Viewers.Unreadable, only: [unreadable: 1]

  attr :artifact, :map, required: true

  def video(%{artifact: %{src: src}} = assigns) when is_binary(src) do
    ~H"""
    <video
      src={@artifact.src}
      controls
      preload="metadata"
      data-part="artifact"
      data-type={@artifact.type}
      data-artifact={@artifact.id}
      class="h-auto max-w-full"
    >
      <.fallback src={@artifact.src} />
    </video>
    """
  end

  def video(assigns), do: unreadable(assigns)

  attr :artifact, :map, required: true

  def audio(%{artifact: %{src: src}} = assigns) when is_binary(src) do
    ~H"""
    <audio
      src={@artifact.src}
      controls
      preload="metadata"
      data-part="artifact"
      data-type={@artifact.type}
      data-artifact={@artifact.id}
      class="w-full"
    >
      <.fallback src={@artifact.src} />
    </audio>
    """
  end

  def audio(assigns), do: unreadable(assigns)

  attr :src, :string, required: true

  defp fallback(assigns) do
    ~H"""
    <a href={@src} download>{dgettext("vocabulary", "Download")}</a>
    """
  end
end
