defmodule LagrangeFonts.FontSlugTest do
  @moduledoc """
  `LagrangeFonts.FontSlug` against the private copies it replaced (task 4.2 of
  `delete-dead-code-and-keep-one-copy-of-each-helper`).

  The reference bodies are those copies verbatim: `fonts.ex`'s and
  `font_hosting.ex`'s `slug/1` for `key/1`, and the two file-name slug
  copies for `file/1`.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- a font family slugs by one key rule and one distinct file-name rule
  use ExUnitProperties

  alias LagrangeFonts.FontSlug

  defp key_reference(family) do
    family
    |> String.trim()
    |> String.downcase()
    |> String.replace(~r/[\s_]+/, "-")
  end

  defp file_reference(family) do
    family
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/, "-")
    |> String.trim("-")
  end

  # Family-like strings: letters, digits, spaces, `_`, `-`, punctuation a
  # stylesheet carries, and some non-ASCII, in any mix.
  defp family do
    one_of([
      string(:printable, max_length: 24),
      member_of(["Inter", "Tight", "Noto", "JP", "_", "-", " ", "\t", ".", "'", "400", "é", "Ü"])
      |> list_of(max_length: 6)
      |> map(&Enum.join/1)
    ])
  end

  @tag subject: "LagrangeFonts.FontSlug.key/1/key-1-body-replaced"
  property "key/1 is the body it replaced" do
    check all(family <- family()) do
      assert FontSlug.key(family) == key_reference(family)
    end
  end

  @tag subject: "LagrangeFonts.FontSlug.file/1"
  property "file/1 is the body it replaced, and a file-name-safe slug or empty" do
    check all(family <- family()) do
      slug = FontSlug.file(family)

      assert slug == file_reference(family)
      assert slug == "" or slug =~ ~r/\A[a-z0-9]+(-[a-z0-9]+)*\z/
    end
  end

  @tag subject: "LagrangeFonts.FontSlug.key/1/two-rules-stay-distinct"
  test "the two rules stay distinct" do
    assert FontSlug.key("Noto Sans JP") == "noto-sans-jp"
    assert FontSlug.file("Noto Sans JP") == "noto-sans-jp"
    assert FontSlug.key("Font.Awesome") == "font.awesome"
    assert FontSlug.file("Font.Awesome") == "font-awesome"
  end
end
