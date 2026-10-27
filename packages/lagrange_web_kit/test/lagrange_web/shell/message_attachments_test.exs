defmodule LagrangeWeb.Shell.MessageAttachmentsTest do
  @moduledoc """
  A sent message's files under its bubble: an image as a thumbnail, any other
  file as an icon and its name, all one viewer group served by the platform.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- a sent message keeps showing the files it carried

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest

  alias LagrangeWeb.Shell.MessageAttachments

  defp draw(attachments) do
    assigns = %{attachments: attachments}

    rendered_to_string(~H"""
    <MessageAttachments.list attachments={@attachments} />
    """)
    |> LazyHTML.from_fragment()
  end

  @tag subject: "LagrangeWeb.Shell.MessageAttachments/image-thumbnail-file-name"
  test "an image is a thumbnail and a PDF is its name, both opening the viewer" do
    html =
      draw([
        %{"id" => "a1", "filename" => "logo.png", "media_type" => "image/png"},
        %{"id" => "a2", "filename" => "brief.pdf", "media_type" => "application/pdf"}
      ])

    assert html
           |> LazyHTML.query("[data-part=message-attachments][data-attachment-group]")
           |> Enum.count() == 1

    assert html
           |> LazyHTML.query("[data-attachment-view]")
           |> LazyHTML.attribute("data-attachment-src") ==
             ["/workspace/assets/a1", "/workspace/assets/a2"]

    assert html
           |> LazyHTML.query("[data-part=message-attachment-preview]")
           |> LazyHTML.attribute("src") ==
             ["/workspace/assets/a1"]

    assert html |> LazyHTML.query("[data-part=message-attachment-name]") |> LazyHTML.text() =~
             "brief.pdf"
  end

  # guards: BUG-027 -- a removed file says so instead of drawing a broken image
  @tag subject: "LagrangeWeb.Shell.MessageAttachments/removed-file-named"
  test "a file the project no longer holds is a removed chip, not a preview" do
    html =
      draw([
        %{"id" => "a1", "filename" => "logo.png", "media_type" => "image/png", "removed" => true}
      ])

    assert html |> LazyHTML.query("[data-part=message-attachment-removed]") |> LazyHTML.text() =~
             "File removed"

    assert html |> LazyHTML.query("[data-attachment-view], img") |> Enum.count() == 0
  end

  @tag subject: "LagrangeWeb.Shell.MessageAttachments/no-files-nothing-drawn"
  test "a message without files draws nothing" do
    assert draw([]) |> LazyHTML.query("[data-part=message-attachments]") |> Enum.count() == 0
  end
end
