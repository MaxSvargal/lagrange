defmodule Axonn.Storage.ContentTest do
  @moduledoc """
  The content inspector.

  ⚠️ This grades the inspector alone; `Axonn.Assets.AcceptedBytesDecidedFromContentTest`
  drives the write path and grades that the **accept path** never reads the filename.
  """
  use ExUnit.Case, async: true

  alias Axonn.Storage.Content

  @png <<0x89, "PNG\r\n", 0x1A, "\n", 0, 0, 0, 13, "IHDR">>
  @jpeg <<0xFF, 0xD8, 0xFF, 0xE0, 0, 16, "JFIF", 0>>
  @gif87 "GIF87a" <> <<1, 0, 1, 0>>
  @gif89 "GIF89a" <> <<1, 0, 1, 0>>
  @webp "RIFF" <> <<36, 0, 0, 0>> <> "WEBPVP8 "
  @avif <<0, 0, 0, 28>> <> "ftypavif" <> <<0, 0, 0, 0>> <> "avifmif1"
  @pdf "%PDF-1.7\n1 0 obj\n"

  describe "the binary formats" do
    @tag subject: "Axonn.Storage.Content/recognised-their-leading-bytes"
    test "are recognised from their leading bytes" do
      assert Content.media_type(@png) == {:ok, "image/png"}
      assert Content.media_type(@jpeg) == {:ok, "image/jpeg"}
      assert Content.media_type(@gif87) == {:ok, "image/gif"}
      assert Content.media_type(@gif89) == {:ok, "image/gif"}
      assert Content.media_type(@webp) == {:ok, "image/webp"}
      assert Content.media_type(@avif) == {:ok, "image/avif"}
      assert Content.media_type(@pdf) == {:ok, "application/pdf"}
    end

    @tag subject: "Axonn.Storage.Content/swallow-their-near-neighbours"
    test "do not swallow their near neighbours" do
      # ⚠️ RIFF is also WAV and AVI. A check that stopped at `RIFF` would store
      # an audio file as an image, and the format tag is the only thing that
      # separates them.
      wav = "RIFF" <> <<36, 0, 0, 0>> <> "WAVEfmt "
      avi = "RIFF" <> <<36, 0, 0, 0>> <> "AVI LIST"

      assert Content.media_type(wav) == {:error, {:unsupported_content, :unrecognised}}
      assert Content.media_type(avi) == {:error, {:unsupported_content, :unrecognised}}

      mp4 = <<0, 0, 0, 24>> <> "ftypisom" <> <<0, 0, 2, 0>>
      assert Content.media_type(mp4) == {:error, {:unsupported_content, :unrecognised}}

      # ⚠️ Two bytes of JPEG SOI are not a JPEG. Any binary may open `0xFF 0xD8`.
      assert Content.media_type(<<0xFF, 0xD8, 0x00, 0x00>>) ==
               {:error, {:unsupported_content, :unrecognised}}
    end

    @tag subject: "Axonn.Storage.Content/never-misread-themselves-header-truncated"
    test "are never misread as themselves when the header is truncated" do
      # ⚠️ The bound is the SIGNATURE's length, and the claim is "not
      # misidentified", not "refused".
      #
      # `0xFF 0xD8 0xFF` is the whole JPEG signature, so a three-byte prefix of a JPEG
      # IS a JPEG. `"%PDF"` and `"GIF"` are good ASCII, so a truncated header is
      # correctly accepted as `text/plain`; what stops stored text executing is
      # `assets/FR-008`, where the bytes are served. What must hold: a partial
      # header never produces the format it is a prefix of, and nothing raises.
      signatures = [
        {@png, 8, "image/png"},
        {@jpeg, 3, "image/jpeg"},
        {@gif89, 6, "image/gif"},
        {@webp, 12, "image/webp"},
        {@avif, 12, "image/avif"},
        {@pdf, 5, "application/pdf"}
      ]

      for {bytes, signature, media_type} <- signatures, length <- 0..(signature - 1) do
        truncated = binary_part(bytes, 0, length)

        assert Content.media_type(truncated) != {:ok, media_type},
               "a #{length}-byte prefix was read as #{media_type}"

        assert match?({:ok, _}, Content.media_type(truncated)) or
                 match?({:error, {:unsupported_content, _}}, Content.media_type(truncated)),
               "a #{length}-byte prefix produced neither an answer nor a named refusal"
      end
    end
  end

  describe "SVG" do
    @tag subject: "Axonn.Storage.Content/refused-name-unrecognised"
    test "is refused by its own name, not as unrecognised" do
      # ⚠️ The distinction IS the requirement. A refusal
      # that says "unrecognised" cannot tell a person why their logo will not
      # upload.
      assert Content.media_type(~s(<svg xmlns="http://www.w3.org/2000/svg"/>)) ==
               {:error, {:unsupported_content, :svg}}
    end

    @tag subject: "Axonn.Storage.Content/refused-however-document-opens"
    test "is refused however the document opens" do
      documents = [
        ~s(<svg/>),
        ~s(<SVG XMLNS="http://www.w3.org/2000/svg"/>),
        "\n\n  <svg />",
        ~s(<?xml version="1.0"?><svg xmlns="http://www.w3.org/2000/svg"/>),
        ~s(<!DOCTYPE svg PUBLIC "-//W3C//DTD SVG 1.1//EN">\n<svg/>),
        <<0xEF, 0xBB, 0xBF>> <> ~s(<svg/>)
      ]

      for document <- documents do
        assert Content.media_type(document) == {:error, {:unsupported_content, :svg}},
               "not refused: #{inspect(document)}"
      end
    end

    @tag subject: "Axonn.Storage.Content/refused-before-text-check-otherwise"
    test "is refused BEFORE the text check, which would otherwise accept it" do
      # An SVG is valid UTF-8. Without the ordering the moduledoc states, this
      # would be stored as `text/plain` and served happily.
      document = "<svg xmlns=\"http://www.w3.org/2000/svg\"><script>alert(1)</script></svg>"

      assert Content.media_type(document) == {:error, {:unsupported_content, :svg}}
      refute Content.media_type(document) == {:ok, "text/plain"}
    end

    @tag subject: "Axonn.Storage.Content/refuse-note-merely-mentions-one"
    test "does not refuse a note that merely mentions one" do
      # A Markdown note quoting SVG markup is a note, not an SVG document.
      note = "# Logo notes\n\nThe designer sent `<svg>` markup; ask for a PNG.\n"

      assert Content.media_type(note) == {:ok, "text/plain"}
    end
  end

  describe "text" do
    @tag subject: "Axonn.Storage.Content/accepted-bytes-valid-utf-8"
    test "is accepted when the bytes are valid UTF-8 without control characters" do
      assert Content.media_type("plain\tascii\r\nlines\n") == {:ok, "text/plain"}
      assert Content.media_type("# Markdown\n\nwith émoji 🎨 and ünïcode\n") == {:ok, "text/plain"}
    end

    @tag subject: "Axonn.Storage.Content/refused-bytes-valid-utf-8"
    test "is refused when the bytes are not valid UTF-8" do
      assert Content.media_type(<<0xFF, 0xFE, 0xFD, 0xFC>>) ==
               {:error, {:unsupported_content, :unrecognised}}
    end

    @tag subject: "Axonn.Storage.Content/refused-nul-byte"
    test "is refused on a NUL byte" do
      assert Content.media_type("looks like text" <> <<0>> <> "then does not") ==
               {:error, {:unsupported_content, :unrecognised}}
    end

    @tag subject: "Axonn.Storage.Content/refused-c0-control-character-other"
    test "is refused on a C0 control character other than tab, newline or return" do
      assert Content.media_type("text\e[31mwith an escape sequence") ==
               {:error, {:unsupported_content, :unrecognised}}

      assert Content.media_type("text with a delete" <> <<0x7F>>) ==
               {:error, {:unsupported_content, :unrecognised}}
    end

    @tag subject: "Axonn.Storage.Content/checked-over-whole-file-sampled"
    test "is checked over the whole file, not a sampled prefix" do
      # ⚠️ A binary opening with a plausible line is how a prefix check stores
      # an executable as text.
      disguised = String.duplicate("harmless header line\n", 100) <> <<0, 1, 2, 3>>

      assert Content.media_type(disguised) == {:error, {:unsupported_content, :unrecognised}}
    end
  end

  describe "the empty file" do
    @tag subject: "Axonn.Storage.Content/refused-named-outcome"
    test "is refused as its own named outcome" do
      # Distinct from `:unrecognised`: nothing was misidentified, there was
      # nothing to identify. A person told "unrecognised" about a zero-byte
      # file looks for a format problem that does not exist.
      assert Content.media_type("") == {:error, {:unsupported_content, :empty}}
    end
  end

  describe "the accepted set" do
    @tag subject: "Axonn.Storage.Content/exactly-recogniser-return"
    test "is exactly what the recogniser can return" do
      # Keeps `accepted/0` honest: it is rendered in the Studio, and a set that
      # drifted from the recogniser would advertise a kind that gets refused.
      returned =
        [@png, @jpeg, @gif89, @webp, @avif, @pdf, "text"]
        |> Enum.map(&Content.media_type/1)
        |> Enum.map(fn {:ok, type} -> type end)
        |> Enum.uniq()
        |> Enum.sort()

      assert returned == Enum.sort(Content.accepted())
    end
  end
end
