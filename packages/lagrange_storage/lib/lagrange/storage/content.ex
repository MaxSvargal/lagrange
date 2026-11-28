defmodule Lagrange.Storage.Content do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  What the platform will accept, decided from the bytes (`assets/FR-002`).

  ⚠️ No parameter takes a filename or a declared content type: a PNG named
  `notes.txt` is stored as an image, a Mach-O binary named `logo.png` refused.

  SVG is a script-bearing format and is refused first, by its own name, before
  the text check would accept it as UTF-8. Text has no magic number: it is
  valid UTF-8 with no NUL and no C0 control but tab, newline and carriage
  return; anything else is refused.

  An accepted text file may be source code: what keeps it from executing is
  `assets/FR-008`, enforced where the bytes are served. An accepted image keeps
  its metadata, EXIF and GPS included (`assets/FR-002`, Principle XII).
  """
  @moduledoc tier: :public

  @type refusal ::
          {:unsupported_content, :svg}
          | {:unsupported_content, :unrecognised}
          | {:unsupported_content, :empty}

  # ⚠️ Ordered, and the order is behaviour. SVG first (see the moduledoc), then
  # the binary formats, then text as the fallback. A map would lose this.
  @doc """
  The media type the bytes are, or a named refusal.

  Returns `{:ok, media_type}` or `{:error, t:refusal/0}`.

  ⚠️ A truncated file is refused, never crashed on. Every clause matches a
  prefix against a binary that may be shorter than the pattern, which is a
  no-match rather than an error — the catch-all below is what turns it into an
  answer.
  """
  @spec media_type(binary()) :: {:ok, String.t()} | {:error, refusal()}
  def media_type(bytes) when is_binary(bytes) do
    cond do
      bytes == "" -> {:error, {:unsupported_content, :empty}}
      svg?(bytes) -> {:error, {:unsupported_content, :svg}}
      true -> recognise(bytes)
    end
  end

  @doc """
  The media types this module can return, for a caller that renders the set.

  Exported so the Studio and a test name the accepted kinds from one place
  rather than each keeping a copy.
  """
  @spec accepted() :: [String.t()]
  def accepted do
    [
      "image/png",
      "image/jpeg",
      "image/gif",
      "image/webp",
      "image/avif",
      "application/pdf",
      "text/plain"
    ]
  end

  defp recognise(<<0x89, "PNG\r\n", 0x1A, "\n", _rest::binary>>), do: {:ok, "image/png"}

  # ⚠️ `0xFF 0xD8 0xFF` and not the two-byte SOI alone. Two bytes match far too much;
  # the third is the start of the first marker and is what makes this a JPEG
  # rather than any binary that happens to open `0xFF 0xD8`.
  defp recognise(<<0xFF, 0xD8, 0xFF, _rest::binary>>), do: {:ok, "image/jpeg"}

  defp recognise(<<"GIF87a", _rest::binary>>), do: {:ok, "image/gif"}
  defp recognise(<<"GIF89a", _rest::binary>>), do: {:ok, "image/gif"}

  # ⚠️ RIFF alone is not WebP -- it is also WAV and AVI. The format tag four
  # bytes past the length field is the discriminator, so both halves are
  # matched and the length between them is skipped rather than read.
  defp recognise(<<"RIFF", _size::binary-size(4), "WEBP", _rest::binary>>),
    do: {:ok, "image/webp"}

  defp recognise(<<_size::binary-size(4), "ftyp", brand::binary-size(4), _rest::binary>>)
       when brand in ["avif", "avis"],
       do: {:ok, "image/avif"}

  defp recognise(<<"%PDF-", _rest::binary>>), do: {:ok, "application/pdf"}

  defp recognise(bytes) do
    if text?(bytes),
      do: {:ok, "text/plain"},
      else: {:error, {:unsupported_content, :unrecognised}}
  end

  # ⚠️ Checked over the WHOLE file, not a sampled prefix. A prefix check is how
  # a binary with a plausible opening line gets stored as text, and the cap in
  # `Lagrange.Storage.Objects` already bounds what this can be asked to scan.
  defp text?(bytes) do
    String.valid?(bytes) and not String.contains?(bytes, <<0>>) and no_control_bytes?(bytes)
  end

  defp no_control_bytes?(bytes) do
    not Enum.any?(:binary.bin_to_list(bytes), fn byte ->
      (byte < 0x20 and byte not in [0x09, 0x0A, 0x0D]) or byte == 0x7F
    end)
  end

  # ⚠️ Byte operations only, never `String`: this runs before the UTF-8 check and
  # `String.downcase/1` crashes on arbitrary binary. A check anchored at byte
  # zero would miss `<SVG`, a BOM or an XML declaration first.
  defp svg?(bytes) do
    head =
      bytes
      |> strip_bom()
      |> binary_part(0, min(byte_size(strip_bom(bytes)), 512))
      |> trim_leading_space()
      |> :binary.bin_to_list()
      |> Enum.map(&lower_ascii/1)
      |> :binary.list_to_bin()

    starts_with?(head, "<svg") or
      ((starts_with?(head, "<?xml") or starts_with?(head, "<!doctype")) and
         :binary.match(head, "<svg") != :nomatch)
  end

  defp starts_with?(head, prefix) do
    byte_size(head) >= byte_size(prefix) and binary_part(head, 0, byte_size(prefix)) == prefix
  end

  defp lower_ascii(byte) when byte in ?A..?Z, do: byte + 32
  defp lower_ascii(byte), do: byte

  defp trim_leading_space(<<byte, rest::binary>>) when byte in [0x20, 0x09, 0x0A, 0x0D],
    do: trim_leading_space(rest)

  defp trim_leading_space(bytes), do: bytes

  defp strip_bom(<<0xEF, 0xBB, 0xBF, rest::binary>>), do: rest
  defp strip_bom(bytes), do: bytes
end
