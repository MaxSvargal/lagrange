# guards: unstated -- a prompt's attached files reach the model as content blocks on the first user message
defmodule Lagrange.ModelAccess.Cli.ReferencesTest do
  use ExUnit.Case, async: true

  alias Lagrange.ModelAccess.Cli.References
  alias Lagrange.ModelAccess.Cli.Stream

  @tag subject: "Lagrange.ModelAccess.Cli.References/image-is-base64-image-block"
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

  @tag subject: "Lagrange.ModelAccess.Cli.References/pdf-is-document-block"
  test "a PDF is a document block and text is inlined" do
    assert [_caption, %{"type" => "document", "source" => %{"media_type" => "application/pdf"}}] =
             References.content("application/pdf", "report.pdf", "%PDF")

    assert [%{"type" => "text", "text" => text}] =
             References.content("text/plain", "notes.txt", "hello")

    assert text =~ "notes.txt"
    assert text =~ "hello"
  end

  @tag subject: "Lagrange.ModelAccess.Cli.References/unreadable-kind-named"
  test "a kind the model cannot read is named rather than dropped" do
    assert [%{"type" => "text", "text" => text}] =
             References.content("image/avif", "photo.avif", "bytes")

    assert text =~ "photo.avif"
  end

  @tag subject: "Lagrange.ModelAccess.Cli.References/put-skips-without-attachments"
  test "put/1 adds nothing without attachments" do
    assert References.put(model: "m") == [model: "m"]
    assert References.put(model: "m", reference_attachments: nil) == [model: "m"]
  end

  # guards: BUG-027 -- an attachment never blows the model's request limits
  @tag subject: "Lagrange.ModelAccess.Cli.References/over-cap-named-too-large"
  test "an image past its cap or the message's budget is named too large, and spends nothing" do
    big = :binary.copy("x", 5 * 1024 * 1024 + 1)

    assert {[%{"type" => "text", "text" => said}], 100} =
             References.within("image/png", "huge.png", big, 100)

    assert said =~ "huge.png"
    assert said =~ "too large to include"

    assert {[_caption, %{"type" => "document"}], 6} =
             References.within("application/pdf", "a.pdf", "%PDF", 10)

    assert {[%{"text" => "The person attached b.pdf, but it is too large to include."}], 3} =
             References.within("application/pdf", "b.pdf", "%PDF", 3)
  end

  # guards: BUG-027 -- a long text file is cut to the budget, not inlined whole
  @tag subject: "Lagrange.ModelAccess.Cli.References/text-cut-to-fit"
  test "a text file past what is left is cut on a character boundary" do
    assert {[%{"text" => text}], 1} = References.within("text/plain", "n.txt", "abcdé", 5)

    assert text =~ "first 4 bytes"
    assert String.ends_with?(text, "abcd")

    assert {[%{"text" => whole}], 4} = References.within("text/plain", "n.txt", "hello", 9)
    assert String.ends_with?(whole, "hello")
  end

  # guards: BUG-157 -- an empty file is named empty, never sent as an empty block
  @tag subject: "Lagrange.ModelAccess.Cli.References/empty-named"
  test "an empty file of any kind is named empty and spends nothing" do
    for type <- ["image/png", "application/pdf", "text/plain"] do
      assert {[%{"type" => "text", "text" => text}], 10} =
               References.within(type, "blank", "", 10)

      assert text =~ "blank, but the file is empty"
    end
  end

  @tag subject: "Lagrange.ModelAccess.Cli.Stream/user-message-carries-references"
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
