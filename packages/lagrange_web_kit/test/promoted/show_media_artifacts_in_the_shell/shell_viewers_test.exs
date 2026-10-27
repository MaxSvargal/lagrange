defmodule LagrangeWeb.Promoted.ShowMediaArtifactsInTheShell.ShellViewersTest.ImagePane do
  @moduledoc false
  use Phoenix.Component

  def render(assigns), do: ~H(<p data-part="image-pane">{@artifact.id}</p>)
end

defmodule LagrangeWeb.Promoted.ShowMediaArtifactsInTheShell.ShellViewersTest do
  @moduledoc """
  Promoted out of the archived change show-media-artifacts-in-the-shell.

  `web-shell/FR-408/S1` -- a video draws through the asset route with metadata-only preload and no autoplay.
  `web-shell/FR-408/S2` -- a product pane wins over a viewer.
  `web-shell/FR-408/S3` -- Markdown with HTML renders as text.
  `web-shell/FR-406/S3` -- an artifact a viewer draws carries `data-viewer` and logs no warning.
  """
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest

  alias LagrangeWeb.Shell.Artifact
  alias LagrangeWeb.Shell.Panes
  alias LagrangeWeb.Promoted.ShowMediaArtifactsInTheShell.ShellViewersTest.ImagePane

  defp artifact(media_type, extra \\ %{}) do
    Map.merge(%{id: "art-1", type: :clip, stage_id: "s", media_type: media_type}, extra)
  end

  defp draw(artifact, panes \\ %Panes{}) do
    (&Artifact.artifact/1)
    |> render_component(artifact: artifact, panes: panes)
    |> LazyHTML.from_fragment()
  end

  defp count(html, selector), do: html |> LazyHTML.query(selector) |> Enum.count()

  @tag scenario: "web-shell/FR-408/S1"
  test "a video is read through the asset route, metadata first, never autoplaying" do
    html = draw(artifact("video/mp4", %{src: "/assets/abc"}))
    video = LazyHTML.query(html, "video")

    assert LazyHTML.attribute(video, "src") == ["/assets/abc"]
    assert LazyHTML.attribute(video, "preload") == ["metadata"]
    assert LazyHTML.attribute(video, "controls") == [""]
    assert LazyHTML.attribute(video, "autoplay") == []
  end

  @tag scenario: "web-shell/FR-408/S2"
  test "a product pane wins over the image viewer" do
    panes = Panes.new!(artifacts: %{clip: ImagePane})
    html = draw(artifact("image/png", %{src: "/assets/abc"}), panes)

    assert count(html, "[data-part='image-pane']") == 1
    assert count(html, "img") == 0
  end

  @tag scenario: "web-shell/FR-408/S3"
  test "Markdown containing a script element renders as text" do
    html = draw(artifact("text/markdown", %{text: "# Hi\n\n<script>alert(1)</script>"}))

    assert count(html, "script") == 0
    assert LazyHTML.text(html) =~ "<script>alert(1)</script>"
  end

  @tag scenario: "web-shell/FR-406/S3"
  test "an artifact a viewer draws is marked and not logged" do
    log =
      capture_log(fn ->
        html = draw(artifact("video/mp4", %{type: :never_registered_clip, src: "/assets/abc"}))

        assert LazyHTML.attribute(LazyHTML.query(html, "[data-viewer]"), "data-viewer") == [
                 "video"
               ]
      end)

    refute log =~ "never_registered_clip"
  end
end
