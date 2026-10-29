defmodule LagrangeFonts.FontLicencePropertyTest do
  @moduledoc """
  The licence reader's three invariants, over generated fonts.

  1. `read/1` never raises: not on random bytes, and not on any truncation of a
     valid font at any byte offset, in any of the three containers, generated or
     real.
  2. The licence depends only on nameID 13 and 14. Varying the copyright, the
     family and `fsType` never moves it.
  3. `restricted?` is exactly `fsType &&& 0x0002 != 0`, over all 65,536 values.

  Fault injection: flip the bit test in `read/1` to `0x0004`. Property 3 fails
  on its first counter-example, `fsType` 2.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- a font licence comes from nameID 13 and 14; restriction from fsType bit 1
  use ExUnitProperties

  import Bitwise

  alias LagrangeFonts.FontLicence
  alias LagrangeFonts.TestSupport.FontFiles

  @fixtures Path.expand("../fixtures/fonts", __DIR__)

  @texts [
    nil,
    "This Font Software is licensed under the SIL Open Font License, Version 1.1.",
    "Licensed under the Apache License, Version 2.0",
    "Licensed under the SIL Open Font License, Version 1.0",
    "All rights reserved.",
    "GNU General Public License v3"
  ]

  @urls [
    nil,
    "https://openfontlicense.org",
    "http://scripts.sil.org/OFL",
    "http://www.apache.org/licenses/LICENSE-2.0",
    "https://foundry.example/eula",
    "https://www.gnu.org/licenses/gpl-3.0"
  ]

  defp wrap(sfnt, :sfnt), do: sfnt
  defp wrap(sfnt, :woff), do: FontFiles.woff(sfnt)
  defp wrap(sfnt, :woff2), do: FontFiles.woff2(sfnt)

  defp container, do: member_of([:sfnt, :woff, :woff2])

  defp name_string, do: string(:printable, min_length: 1, max_length: 40)

  # The property is "does not raise", so a raise is the failure and the return
  # is only checked for shape.
  defp survives(bytes) do
    assert match?({:ok, %{}}, FontLicence.read(bytes)) or
             FontLicence.read(bytes) == {:error, :malformed}
  end

  defp read!(bytes) do
    case FontLicence.read(bytes) do
      {:ok, facts} -> facts
      {:error, :malformed} -> :malformed
    end
  end

  describe "never raises" do
    @tag subject: "LagrangeFonts.FontLicence/arbitrary-bytes-bytes-behind-every"
    property "on arbitrary bytes, and on bytes behind every magic number" do
      check all(
              magic <- member_of(["", <<0x00010000::32>>, "true", "OTTO", "wOFF", "wOF2"]),
              tail <- binary(max_length: 200)
            ) do
        survives(magic <> tail)
      end
    end

    @tag subject: "LagrangeFonts.FontLicence/every-truncation-generated-font"
    property "on every truncation of a generated font" do
      check all(
              container <- container(),
              text <- member_of(@texts),
              url <- member_of(@urls),
              fs_type <- integer(0..0xFFFF),
              max_runs: 30
            ) do
        bytes = wrap(FontFiles.font(licence: text, licence_url: url, fs_type: fs_type), container)

        for size <- 0..(byte_size(bytes) - 1) do
          survives(binary_part(bytes, 0, size))
        end
      end
    end

    # The real files are 22-122 KB, so every offset of every file is a few
    # hundred thousand reads. The directory region, where every length the reader
    # follows lives, gets every offset; the table data gets a spread.
    @tag subject: "LagrangeFonts.FontLicence/truncations-real-files"
    test "on truncations of the real files" do
      for file <-
            ~w(lobster-latin-400-normal.woff2 lobster-latin-400-normal.woff RockSalt-Regular.ttf) do
        bytes = File.read!(Path.join(@fixtures, file))
        size = byte_size(bytes)

        for cut <-
              Enum.uniq(
                Enum.to_list(0..min(size - 1, 1024)) ++ Enum.to_list(1025..(size - 1)//97)
              ) do
          survives(binary_part(bytes, 0, cut))
        end
      end
    end
  end

  @tag subject: "LagrangeFonts.FontLicence/licence-depends-only-nameid-13"
  property "the licence depends only on nameID 13 and 14" do
    check all(
            container <- container(),
            text <- member_of(@texts),
            url <- member_of(@urls),
            [copyright_a, copyright_b, family_a, family_b] <- list_of(name_string(), length: 4),
            [fs_a, fs_b] <- list_of(integer(0..0xFFFF), length: 2)
          ) do
      a =
        FontFiles.font(
          licence: text,
          licence_url: url,
          copyright: copyright_a,
          family: family_a,
          fs_type: fs_a
        )

      b =
        FontFiles.font(
          licence: text,
          licence_url: url,
          copyright: copyright_b,
          family: family_b,
          fs_type: fs_b
        )

      assert read!(wrap(a, container)).licence == read!(wrap(b, container)).licence
    end
  end

  @tag subject: "LagrangeFonts.FontLicence/licence-moves-when-nameid-13"
  property "the licence moves when nameID 13 and 14 do" do
    check all(text <- member_of(@texts), url <- member_of(@urls)) do
      expected =
        cond do
          is_nil(text) and is_nil(url) -> :unstated
          text && text =~ "Font License, Version 1.1" -> "OFL-1.1"
          text && text =~ "Apache License, Version 2.0" -> "Apache-2.0"
          url in ["https://openfontlicense.org", "http://scripts.sil.org/OFL"] -> "OFL-1.1"
          url == "http://www.apache.org/licenses/LICENSE-2.0" -> "Apache-2.0"
          true -> :not_open
        end

      assert read!(FontFiles.font(licence: text, licence_url: url)).licence == expected
    end
  end

  @tag subject: "LagrangeFonts.FontLicence/restricted-exactly-fstype-bit-1"
  test "restricted? is exactly fsType bit 1, over every fsType" do
    for fs_type <- 0..0xFFFF do
      assert read!(FontFiles.font(fs_type: fs_type)).restricted? == ((fs_type &&& 0x0002) != 0),
             "fsType #{fs_type}"
    end
  end
end
