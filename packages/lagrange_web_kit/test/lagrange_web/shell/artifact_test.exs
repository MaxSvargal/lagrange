defmodule LagrangeWeb.Shell.ArtifactTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias LagrangeWeb.Shell.Artifact
  alias LagrangeWeb.Shell.Panes

  defp artifact(media_type, extra \\ %{}) do
    Map.merge(%{id: "art-1", type: :clip, stage_id: "s", media_type: media_type}, extra)
  end

  defp draw(artifact) do
    (&Artifact.artifact/1)
    |> render_component(artifact: artifact, panes: %Panes{})
    |> LazyHTML.from_fragment()
  end

  defp count(html, selector), do: html |> LazyHTML.query(selector) |> Enum.count()

  @tag subject: "LagrangeWeb.Shell.Panes/unreadable-artifact-says-so-unknown-type"
  test "an unreadable artifact says so and an unknown type keeps the placeholder" do
    assert LazyHTML.text(draw(artifact("image/png"))) =~ "could not be read"

    html = draw(artifact("application/zip"))
    assert count(html, "[data-part='artifact'][data-type='clip']") == 1
  end

  @tag subject: "LagrangeWeb.Shell.Panes/json-is-collapsible-tree"
  test "JSON is a collapsible tree" do
    html = draw(artifact("application/json", %{text: ~s({"a":{"b":[1,2]}})}))
    assert count(html, "details") == 3
  end
end
