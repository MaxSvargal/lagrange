defmodule LagrangeFonts.FontSlug do
  @moduledoc """
  The two slugs a font family is reduced to. They are deliberately different
  rules, and neither may be changed to the other.

    * `key/1` indexes the compile-time tables in
      `LagrangeFonts.Fonts` and groups hosted faces by family in
      `LagrangeFonts.FontHosting`. It keeps every character but
      whitespace and `_`, so `"Inter"` and `"Inter Tight"` stay apart.
    * `file/1` names files written into a generated application:
      `<slug>-<weight>-<style>.<ext>` and `LICENSE-<slug>.txt`. Its output is
      persisted inside apps already built, so changing it would rename their
      files on the next build.
  """
  @moduledoc tier: :public

  @doc "The lookup key: trimmed, downcased, each run of whitespace or `_` as `-`."
  @spec key(String.t()) :: String.t()
  def key(family) do
    family
    |> String.trim()
    |> String.downcase()
    |> String.replace(~r/[\s_]+/, "-")
  end

  @doc "The file-name slug: downcased, each run of other than `[a-z0-9]` as `-`, trimmed of `-`."
  @spec file(String.t()) :: String.t()
  def file(text) do
    text
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/, "-")
    |> String.trim("-")
  end
end
