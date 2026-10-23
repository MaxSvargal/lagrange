# guards: unstated -- a prompt's attached files reach the model as content blocks on the first user message
defmodule Axonn.ModelAccess.Cli.ReferencesTest do
  use ExUnit.Case, async: true

  alias Axonn.ModelAccess.Cli.References
  alias Axonn.ModelAccess.Cli.Stream

  @tag subject: "Axonn.ModelAccess.Cli.References/image-is-base64-image-block"
  test "an image is a caption and a base64 image block" do
    assert [caption, image] = References.content("image/png", "logo.png", "png-bytes")

    assert caption == %{"type" => "text", "text" => "Attached image: logo.png"}

    assert image == %{
             "type" => "image",
             "source" => %{
               "type" => "base64",
               "media_type" => "image/png",
               "data" => Base.encode64("png-bytes")
             }
           }
  end

  @tag subject: "Axonn.ModelAccess.Cli.References/pdf-is-document-block"
  test "a PDF is a document block and text is inlined" do
    assert [_caption, %{"type" => "document", "source" => %{"media_type" => "application/pdf"}}] =
             References.content("application/pdf", "report.pdf", "%PDF")

    assert [%{"type" => "text", "text" => text}] =
             References.content("text/plain", "notes.txt", "hello")

    assert text =~ "notes.txt"
    assert text =~ "hello"
  end

  @tag subject: "Axonn.ModelAccess.Cli.References/unreadable-kind-named"
  test "a kind the model cannot read is named rather than dropped" do
    assert [%{"type" => "text", "text" => text}] =
             References.content("image/avif", "photo.avif", "bytes")

    assert text =~ "photo.avif"
  end

  @tag subject: "Axonn.ModelAccess.Cli.References/put-skips-without-run-or-resume"
  test "put/1 pops the attachments and adds nothing without them or on resume" do
    assert References.put(model: "m") == [model: "m"]

    attachments = {"tenant", [%{"id" => "a1", "filename" => "logo.png"}]}

    assert References.put(reference_attachments: attachments, resume_session_id: "s") == [
             resume_session_id: "s"
           ]
  end

  @tag subject: "Axonn.ModelAccess.Cli.Stream/user-message-carries-references"
  test "the first user message is the prompt alone, or the prompt then the references" do
    plain = "Summarize the report" |> Stream.user_message() |> Jason.encode!() |> Jason.decode!()
    assert plain["message"]["content"] == "Summarize the report"

    blocks = References.content("image/png", "logo.png", "png-bytes")

    with_files =
      "Summarize the report" |> Stream.user_message(blocks) |> Jason.encode!() |> Jason.decode!()

    assert [%{"type" => "text", "text" => "Summarize the report"} | ^blocks] =
             with_files["message"]["content"]
  end
end
