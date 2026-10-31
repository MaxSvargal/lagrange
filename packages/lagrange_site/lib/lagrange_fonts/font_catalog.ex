defmodule LagrangeFonts.FontCatalog do
  @moduledoc """
  The font families the built application can host, as packages.

  Every family Fontsource publishes as `@fontsource/<id>` -- the packages the
  fullstack phase installs to self-host a face the design phase linked from a
  CDN. A family absent from here is one a design could render and the built
  application could not ship.

  Embedded at compile time from the generated file under `priv/`, never read
  at runtime, so a build with no network still gets a real answer instead of
  silently finding no fonts.

  Refresh with `mix lagrange_site.refresh_font_catalog`, which fetches
  `#{"https://api.fontsource.org/v1/fonts"}`, keeps the openly licensed
  families, and rewrites the file; review the diff like any other change. A
  family published after the last refresh is substituted rather than used.
  """

  @source "https://api.fontsource.org/v1/fonts"

  # Licences under which a family can be bundled into a customer's build and
  # served from it. Fontsource publishes only open faces today; the filter is
  # here so that stops being an assumption the day it stops being true.
  @open_licences ~w(ofl-1.1 apache-2.0 ufl-1.0 mit cc0-1.0 unlicense)

  @path Path.expand("../../priv/fontsource_catalog.json", __DIR__)
  @external_resource @path

  @families (case File.read(@path) do
               {:ok, body} ->
                 body
                 |> Jason.decode!()
                 |> Map.fetch!("families")
                 |> Map.new(fn [id, family] -> {id, family} end)

               {:error, reason} ->
                 raise """
                 the hostable font catalog is not at #{@path} (#{:file.format_error(reason)}).

                 `LagrangeFonts.FontCatalog` embeds it at compile time.
                 Run `mix lagrange_site.refresh_font_catalog` and build again.
                 """
             end)

  if map_size(@families) == 0 do
    raise "the hostable font catalog at #{@path} is empty; refresh it rather than shipping a build that can host no typeface"
  end

  @doc "Where the catalog is generated from."
  @spec source() :: String.t()
  def source, do: @source

  @doc "Where the generated catalog is written, for the refresh task."
  @spec path() :: String.t()
  def path, do: @path

  @doc """
  The embedded catalog: package id (`@fontsource/<id>`) to family name.
  """
  @spec families() :: %{String.t() => String.t()}
  def families, do: @families

  @doc """
  Whether a family name is hostable in the given catalog, compared on the
  package id Fontsource derives from it -- lowercased, whitespace hyphenated.
  """
  @spec hostable?(String.t(), %{String.t() => String.t()}) :: boolean()
  def hostable?(family, catalog \\ @families) when is_binary(family),
    do: Map.has_key?(catalog, id(family))

  @doc "The Fontsource package id a family name maps to."
  @spec id(String.t()) :: String.t()
  def id(family) do
    family
    |> String.trim()
    |> String.downcase()
    |> String.replace(~r/[\s_]+/, "-")
  end

  @doc """
  The catalog file's contents for a Fontsource API response body.

  Pure, so the refresh's filtering and ordering is graded without a network.
  One `[id, family]` pair per line, sorted by id, so a refresh's diff names
  exactly the families that came and went.
  """
  @spec render([map()]) :: String.t()
  def render(fonts) when is_list(fonts) do
    pairs =
      fonts
      |> Enum.filter(&open?/1)
      |> Enum.map(&[Map.fetch!(&1, "id"), Map.fetch!(&1, "family")])
      |> Enum.uniq_by(&hd/1)
      |> Enum.sort()

    lines = Enum.map_join(pairs, ",\n", &("    " <> Jason.encode!(&1)))

    """
    {
      "source": #{Jason.encode!(@source)},
      "families": [
    #{lines}
      ]
    }
    """
  end

  defp open?(%{"id" => id, "family" => family, "license" => licence})
       when is_binary(id) and is_binary(family) and is_binary(licence),
       do: String.downcase(licence) in @open_licences

  defp open?(_font), do: false
end
