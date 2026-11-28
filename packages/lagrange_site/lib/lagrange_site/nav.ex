defmodule LagrangeSite.Nav do
  @moduledoc """
  The pages a reference's own navigation declares, read off the capture
  already recorded.

  A candidate is a link the reference put in a navigation landmark: its label,
  the URL it points at, and the path this platform would serve the generated
  page at. Nothing here fetches anything: the input is the markup on the
  reference row.

  Only same-host links count, with a leading `www.` stripped from both sides;
  a URL a person types is refused by the same rule at the surface and then
  meets `LagrangeSite.Fetch`'s robots, size and address rules. An icon-only
  link keeps a `nil` label, and the surface shows its path.
  """
  @moduledoc tier: :public

  alias LagrangeSite.Html

  @type candidate :: %{
          label: String.t() | nil,
          url: String.t(),
          path: String.t()
        }

  #
  # ⚠️ Truncation can make two paths equal, so de-duplication runs after
  # slugging, not on the source URL.
  @path_bound 48

  @landmarks ["nav", "[role=\"navigation\"]"]

  @schemes ~w(http https)

  @doc """
  Every page the capture's navigation declares, in document order.

  The capture is the reference row's own shape -- `source_url` and `markup`.
  A capture with no navigation returns `[]`; so does one with no `source_url`,
  because "same host as the reference" has no answer when the reference has no
  host, and guessing one would admit every link on the page.

      iex> LagrangeSite.Nav.candidates(%{
      ...>   source_url: "https://shop.example/",
      ...>   markup: "<nav><a href=\\"/menu\\">Menu</a><a href=\\"https://x.test/a\\">Off</a></nav>"
      ...> })
      [%{label: "Menu", url: "https://shop.example/menu", path: "/menu"}]

      iex> LagrangeSite.Nav.candidates(%{
      ...>   source_url: "https://shop.example/",
      ...>   markup: "<body><a href=\\"/menu\\">Menu</a></body>"
      ...> })
      []
  """
  @spec candidates(%{optional(any()) => any()}) :: [candidate()]
  def candidates(capture) do
    markup = get(capture, :markup)
    source_url = get(capture, :source_url)

    with true <- is_binary(markup) and is_binary(source_url),
         %URI{host: host} when is_binary(host) <- URI.parse(source_url) do
      document = LazyHTML.from_document(markup)

      document
      |> base_url(source_url)
      |> links(document)
      |> Enum.flat_map(&candidate(&1, host))
      |> Enum.uniq_by(& &1.path)
    else
      _no_capture -> []
    end
  end

  @doc """
  Whether a URL is on the same host as a capture, exported so the surface that
  screens a typed page asks the question the candidate
  filter answers rather than restating it -- the one same-host rule.

  A path (no scheme, no host) is a page on the reference itself, so it answers
  `true` when the reference has a host. Everything else must be http(s) on the
  reference's host, compared without case and without a leading `www.`.

      iex> LagrangeSite.Nav.same_host?("/about", "https://www.shop.example/")
      true
      iex> LagrangeSite.Nav.same_host?("https://SHOP.example/a", "https://www.shop.example/")
      true
      iex> LagrangeSite.Nav.same_host?("ftp://www.shop.example/a", "https://www.shop.example/")
      false
  """
  @spec same_host?(String.t(), String.t()) :: boolean()
  def same_host?(url, source_url) when is_binary(url) and is_binary(source_url) do
    case {URI.parse(url), URI.parse(source_url)} do
      {_url, %URI{host: reference}} when not is_binary(reference) -> false
      {%URI{scheme: nil, host: nil}, _reference} -> true
      {_url, %URI{host: reference}} -> on_host?(url, reference)
    end
  end

  def same_host?(_url, _source_url), do: false

  @doc """
  The path a URL would be served at: its own path, slugged and truncated.

  Exported for the same reason `same_host?/2` is -- a typed page gets its path
  from here, so a person's page and a candidate cannot be served at two
  differently-derived addresses.

      iex> LagrangeSite.Nav.path_for("https://shop.example/Pages/Our Story/")
      "/pages-our-story"
      iex> LagrangeSite.Nav.path_for("https://shop.example/")
      "/"
  """
  @spec path_for(String.t()) :: String.t()
  def path_for(url) when is_binary(url) do
    url
    |> URI.parse()
    |> Map.get(:path)
    |> to_string()
    |> decode()
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/u, "-")
    |> String.trim("-")
    |> String.slice(0, @path_bound)
    |> String.trim("-")
    |> case do
      "" -> "/"
      slug -> "/" <> slug
    end
  end

  defp links(base, document) do
    @landmarks
    |> Enum.map_join(", ", & &1)
    |> then(&LazyHTML.query(document, &1))
    |> LazyHTML.to_tree()
    |> anchors()
    |> Enum.map(fn {href, text} -> {absolute(href, base), text} end)
  end

  defp anchors(nodes) when is_list(nodes), do: Enum.flat_map(nodes, &anchors/1)

  defp anchors({"a", attrs, children}) do
    case Html.attribute(attrs, "href", :case_insensitive) do
      nil -> []
      href -> [{href, text(children)}]
    end
  end

  defp anchors({tag, _attrs, children}) when is_binary(tag), do: anchors(children)
  defp anchors(_text_or_comment), do: []

  defp candidate({url, label}, host) do
    path = path_for(url)

    if on_host?(url, host) and path != "/" do
      [%{label: label, url: url, path: path}]
    else
      []
    end
  end

  defp on_host?(url, host) do
    case URI.parse(url) do
      %URI{scheme: scheme, host: found} when is_binary(found) ->
        scheme in @schemes and normalize(found) == normalize(host)

      _hostless ->
        false
    end
  end

  defp text(children) do
    children
    |> strings()
    |> Enum.join(" ")
    |> String.replace(~r/\s+/u, " ")
    |> String.trim()
    |> case do
      "" -> nil
      label -> label
    end
  end

  defp strings(nodes) when is_list(nodes), do: Enum.flat_map(nodes, &strings/1)
  defp strings(text) when is_binary(text), do: [text]
  defp strings({tag, _attrs, children}) when is_binary(tag), do: strings(children)
  defp strings(_comment), do: []

  # ⚠️ Decoded before slugging, so `/our%20story` is not served at `/our-20story`.
  defp decode(path) do
    URI.decode(path)
  rescue
    _malformed -> path
  end

  defp normalize(host) do
    host |> String.downcase() |> String.replace_prefix("www.", "")
  end

  defp base_url(document, page_url) do
    document
    |> LazyHTML.query("base")
    |> LazyHTML.attribute("href")
    |> Enum.find(&(is_binary(&1) and String.trim(&1) != ""))
    |> case do
      nil -> page_url
      href -> absolute(href, page_url)
    end
  end

  defp absolute(href, base) do
    base |> URI.merge(href) |> URI.to_string()
  rescue
    _error -> href
  end

  defp get(capture, key) when is_map(capture),
    do: Map.get(capture, key) || Map.get(capture, Atom.to_string(key))

  defp get(_capture, _key), do: nil
end
