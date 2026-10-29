defmodule LagrangeFonts.FontLicenceTest do
  @moduledoc """
  The licence reader against real fonts, graded by a published reader.

  The fixtures under `test/fixtures/fonts/` are real shipped files, each
  with its licence beside it:

  - `lobster-latin-400-normal.woff2` and `.woff`, from npm `@fontsource/lobster`
    5.3.0 (SIL OFL 1.1, `lobster-LICENSE-OFL.txt`)
  - `RockSalt-Regular.ttf`, from `google/fonts` `apache/rocksalt`
    (Apache-2.0, `RockSalt-LICENSE-Apache-2.0.txt`).

  The oracle is fontTools 4.65.0, run 2026-09-22 as
  `python names.py <files>`, where `names.py` prints `TTFont(p).flavor`,
  `TTFont(p)["OS/2"].fsType` and, for nameID 0/13/14,
  `name.getName(id, 3, 1, 0x409) or name.getName(id, 1, 0, 0)`:

      lobster-latin-400-normal.woff2 woff2 fsType=0
        0 'Copyright 2010 The Lobster Project Authors (https://github.com/impallari/The-Lobster-Font), with Reserved Font Name "Lobster".'
        13 None
        14 'http://scripts.sil.org/OFL'
      lobster-latin-400-normal.woff woff fsType=0
        (the same three names)
      RockSalt-Regular.ttf None fsType=0
        0 'Copyright (c) 2010 by Font Diner, Inc DBA Sideshow. All rights reserved.'
        13 'Licensed under the Apache License, Version 2.0'
        14 'http://www.apache.org/licenses/LICENSE-2.0'

  `fc-query` was the other candidate and is not usable: fontconfig exposes no
  property for nameID 13 or 14.

  The real WOFF 1.0 file earned its place on the first run: the reader skipped 26
  header bytes after `numTables` where the format has 30, and the generated
  fonts in the contract never noticed because nothing else was wrong with them.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- a font's licence is read from its own name table, never from the page

  alias LagrangeFonts.FontLicence
  alias LagrangeFonts.TestSupport.FontFiles

  @fixtures Path.expand("../fixtures/fonts", __DIR__)

  @lobster_copyright ~s(Copyright 2010 The Lobster Project Authors \(https://github.com/impallari/The-Lobster-Font\), with Reserved Font Name "Lobster".)

  defp fixture(name), do: File.read!(Path.join(@fixtures, name))

  describe "real files, as fontTools reads them" do
    for {file, format} <- [
          {"lobster-latin-400-normal.woff2", :woff2},
          {"lobster-latin-400-normal.woff", :woff}
        ] do
      @tag subject: "LagrangeFonts.FontLicence.read/1/ofl-1-1-from-url/#{file}"
      test "#{file} is OFL-1.1 from its URL alone" do
        assert {:ok, facts} = FontLicence.read(fixture(unquote(file)))

        assert facts == %{
                 format: unquote(format),
                 licence: "OFL-1.1",
                 restricted?: false,
                 copyright: @lobster_copyright,
                 licence_text: nil,
                 licence_url: "http://scripts.sil.org/OFL"
               }
      end
    end

    @tag subject: "LagrangeFonts.FontLicence.read/1/rocksalt-regular-ttf-apache-2"
    test "RockSalt-Regular.ttf is Apache-2.0" do
      assert {:ok, facts} = FontLicence.read(fixture("RockSalt-Regular.ttf"))

      assert facts == %{
               format: :sfnt,
               licence: "Apache-2.0",
               restricted?: false,
               copyright:
                 "Copyright (c) 2010 by Font Diner, Inc DBA Sideshow. All rights reserved.",
               licence_text: "Licensed under the Apache License, Version 2.0",
               licence_url: "http://www.apache.org/licenses/LICENSE-2.0"
             }
    end
  end

  describe "the four licence outcomes" do
    @tag subject: "LagrangeFonts.FontLicence.read/1/ofl-text-without-url"
    test "OFL text without a URL" do
      font =
        FontFiles.font(
          licence: "This Font Software is licensed under the SIL Open Font License, Version 1.1."
        )

      assert {:ok, %{licence: "OFL-1.1"}} = FontLicence.read(font)
    end

    @tag subject: "LagrangeFonts.FontLicence.read/1/openfontlicense-org-alone"
    test "openfontlicense.org alone" do
      font = FontFiles.font(licence_url: "https://openfontlicense.org")
      assert {:ok, %{licence: "OFL-1.1"}} = FontLicence.read(font)
    end

    @tag subject: "LagrangeFonts.FontLicence.read/1/licence-stated-neither"
    test "a licence that is stated and is neither" do
      font =
        FontFiles.font(
          licence: "All rights reserved. Licensed per seat.",
          licence_url: "https://foundry.example/eula"
        )

      assert {:ok, %{licence: :not_open}} = FontLicence.read(font)
    end

    @tag subject: "LagrangeFonts.FontLicence.read/1/ofl-1-0-not-ofl"
    test "OFL 1.0 is not OFL 1.1" do
      font = FontFiles.font(licence: "Licensed under the SIL Open Font License, Version 1.0")
      assert {:ok, %{licence: :not_open}} = FontLicence.read(font)
    end

    @tag subject: "LagrangeFonts.FontLicence.read/1/neither-nameid-13-nor-14"
    test "neither nameID 13 nor 14" do
      assert {:ok, %{licence: :unstated, licence_text: nil, licence_url: nil}} =
               FontLicence.read(FontFiles.font(copyright: "Copyright 2026 Nobody"))
    end
  end

  describe "the same face in every container" do
    for {wrap, format} <- [{:sfnt, :sfnt}, {:woff, :woff}, {:woff2, :woff2}] do
      @tag subject: "LagrangeFonts.FontLicence.read/1/case/#{wrap}"
      test "#{wrap}" do
        sfnt = FontFiles.font(licence_url: "https://openfontlicense.org", fs_type: 0x0002)
        bytes = if unquote(wrap) == :sfnt, do: sfnt, else: apply(FontFiles, unquote(wrap), [sfnt])

        assert {:ok, %{format: unquote(format), licence: "OFL-1.1", restricted?: true}} =
                 FontLicence.read(bytes)
      end
    end
  end

  describe "anything else is malformed" do
    for {label, bytes} <- [
          {"empty", ""},
          {"a stylesheet", "@font-face { font-family: X }"},
          {"a collection", "ttcf" <> :binary.copy(<<0>>, 40)},
          {"a WOFF2 whose stream is not Brotli", "wOF2" <> :binary.copy(<<0>>, 44) <> <<5, 10>>}
        ] do
      @tag subject: "LagrangeFonts.FontLicence.read/1/anything-else-malformed/#{label}"
      test label do
        assert FontLicence.read(unquote(bytes)) == {:error, :malformed}
      end
    end

    @tag subject: "LagrangeFonts.FontLicence.read/1/font-without-os-2-table"
    test "a font without an OS/2 table" do
      assert FontLicence.read(FontFiles.sfnt([{"name", FontFiles.name_table([{0, "x"}])}])) ==
               {:error, :malformed}
    end

    @tag subject: "LagrangeFonts.FontLicence.read/1/woff-table-whose-zlib-stream"
    test "a WOFF table whose zlib stream inflates past its declared length" do
      <<head::binary-44, tag::binary-4, offset::32, stored::32, _original::32, rest::binary>> =
        FontFiles.woff(FontFiles.font(licence_url: "https://openfontlicense.org"))

      lying = <<head::binary, tag::binary, offset::32, stored::32, stored + 1::32, rest::binary>>
      assert FontLicence.read(lying) == {:error, :malformed}
    end
  end
end
