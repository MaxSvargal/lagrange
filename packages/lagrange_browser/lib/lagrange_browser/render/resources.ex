defmodule LagrangeBrowser.Render.Resources do
  @moduledoc """
  Fetches what a design document loads from the web, because the render
  sandbox has no network (`LagrangeBrowser.BrowserSandbox`): the document is
  model output that runs scripts. `render.mjs` answers the browser's
  requests by URL from disk.

  `prefetch/3` writes `resources/<sha256 of the body>` and `resources.json`
  (`{url => {file, content_type, status}}`) into the render directory and
  returns plain-English notes on what failed. The document is never
  rewritten.

  What is fetched: absolute `http(s)` URLs (and protocol-relative ones) from
  `src`, `srcset`, `poster`, `<link rel=stylesheet|preload|modulepreload|icon
  href>`, SVG `<image>`/`<use>` `href`, and CSS `url(...)` and `@import` in
  `<style>` and `style=""`. A fetched stylesheet's own `url(...)`s and
  `@import`s are resolved against it and fetched too, one level down. Stylesheets
  and scripts go before images, so fonts make the cap on a photo-heavy page.

  A module graph is not in the markup (`three.module.js` imports its core
  relatively; `"three"` means what the importmap says). So importmap targets
  and inline module specifiers are fetched, and every fetched module is
  scanned for static and literal dynamic imports: relative against the module,
  bare through the importmap, four levels down, at most 60 extra modules.

  Every fetch goes through `LagrangeSite.Fetch`: the URLs are
  chosen by the model, so they are checked and refused like any other
  untrusted address, with redirects re-checked hop by hop. A refusal becomes
  a note, never a failed render.

  A desktop Chrome `user-agent` is sent because Google Fonts decides the font
  format from it; the sandboxed browser is Chromium, so the prefetch asks as
  Chromium.

  What it cannot reach: anything a script requests at run time (a `fetch()`,
  an `import()` of a computed specifier, a font a JavaScript loader injects)
  was never in the markup or a module's source to extract. `render.mjs`
  aborts those at once and lists them, and `LagrangeBrowser.Render.Browser`
  turns the list into a note.
  """

  alias LagrangeSite.Fetch

  @max_resources 60
  @max_modules 60
  @module_depth 4
  @concurrency 12
  @per_resource_ms 8_000
  @budget_ms 25_000
  # Disk, not memory: bodies are written as they arrive. 40 MB is far past any
  # reasonable page and well short of filling a tmpfs.
  @max_total_bytes 40_000_000
  @listed_in_note 6

  @user_agent "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 " <>
                "(KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36"

  @link_rels ~w(stylesheet preload modulepreload icon apple-touch-icon)

  @type entry :: %{file: String.t(), content_type: String.t(), status: pos_integer()}

  @typedoc """
  `resources` is what was written; `attempted` every URL a fetch was tried for,
  written or not, so the renderer's own blocked list can leave out what these
  notes already explain; `notes` is for the designer.
  """
  @type result :: %{
          resources: %{String.t() => entry()},
          attempted: MapSet.t(String.t()),
          notes: [String.t()]
        }

  @doc "The cap on resources fetched for one document, both levels together."
  @spec max_resources() :: pos_integer()
  def max_resources, do: @max_resources

  @doc """
  Prefetches the document's resources into `dir`. Never fails: whatever could
  not be fetched is a note.

  Options: `:fetch` (`(url, keyword) -> {:ok, response} | {:error, refusal}`,
  default `Fetch.get/2` under `:destination`), `:budget_ms`, `:per_resource_ms`, `:max_resources`,
  `:max_modules`.
  """
  @spec prefetch(String.t(), String.t(), keyword()) :: {:ok, result()}
  def prefetch(html, dir, opts \\ []) do
    deadline = now() + Keyword.get(opts, :budget_ms, @budget_ms)
    cap = Keyword.get(opts, :max_resources, @max_resources)
    %{critical: critical, assets: assets} = extract(html)
    %{importmap: importmap, entries: entries, seeds: seeds} = modules(html)
    critical = Enum.uniq(critical ++ entries)

    first = fetch_all(Enum.take(critical, cap), deadline, opts)

    graph =
      first
      |> Enum.filter(fn {url, result} -> url in seeds and script?(result) end)
      |> crawl(importmap, MapSet.new(critical), deadline, opts)

    children =
      first
      |> Enum.filter(fn {_url, result} -> stylesheet?(result) end)
      |> Enum.flat_map(fn {url, {:ok, response}} -> stylesheet_urls(response.body, url) end)

    seen = MapSet.new(critical ++ Enum.map(graph, &elem(&1, 0)))
    rest = Enum.uniq(children ++ assets) |> Enum.reject(&MapSet.member?(seen, &1))
    room = max(cap - length(first), 0)
    second = fetch_all(Enum.take(rest, room), deadline, opts)
    dropped = length(critical) - length(first) + max(length(rest) - room, 0)

    fetched = first ++ graph ++ second
    File.mkdir_p!(Path.join(dir, "resources"))
    {map, failures} = write(fetched, dir)
    File.write!(Path.join(dir, "resources.json"), Jason.encode!(map))

    {:ok,
     %{
       resources: map,
       attempted: MapSet.new(fetched, &elem(&1, 0)),
       notes: notes(failures, dropped, cap)
     }}
  end

  @doc """
  The absolute URLs a document names, split into what the page cannot style
  itself without (`critical`: stylesheets and scripts) and everything else.
  Deduplicated, in document order.
  """
  @spec extract(String.t()) :: %{critical: [String.t()], assets: [String.t()]}
  def extract(html) do
    doc = LazyHTML.from_document(html)

    stylesheets =
      for node <- LazyHTML.query(doc, "link[href]"),
          rel <- LazyHTML.attribute(node, "rel"),
          rel |> String.downcase() |> String.split() |> Enum.any?(&(&1 in @link_rels)),
          href <- LazyHTML.attribute(node, "href"),
          do: href

    scripts = LazyHTML.query(doc, "script[src]") |> LazyHTML.attribute("src")

    css =
      Enum.map(LazyHTML.query(doc, "style"), &LazyHTML.text/1) ++
        (LazyHTML.query(doc, "[style]") |> LazyHTML.attribute("style"))

    assets =
      (LazyHTML.query(doc, "[src]") |> LazyHTML.attribute("src")) ++
        Enum.flat_map(LazyHTML.query(doc, "[srcset]") |> LazyHTML.attribute("srcset"), &srcset/1) ++
        (LazyHTML.query(doc, "[poster]") |> LazyHTML.attribute("poster")) ++
        (LazyHTML.query(doc, "image[href], use[href]") |> LazyHTML.attribute("href"))

    # An `@import` in a `<style>` is a stylesheet as much as a `<link>` is, and
    # it is how a Google Fonts sheet is most often pulled in, so it goes first
    # and its own `url(...)`s are followed.
    imports = Enum.flat_map(css, &css_imports/1)
    critical = absolute(stylesheets ++ imports ++ scripts)
    from_css = Enum.flat_map(css, &css_urls/1) |> absolute()

    %{
      critical: critical,
      assets: Enum.uniq(from_css ++ absolute(assets)) -- critical
    }
  end

  @doc """
  What a document's ES modules start from: its importmap (`specifier =>
  absolute URL`; a relative target is dropped, since the document has no
  address of its own to resolve it against), the URLs to fetch with the
  scripts (`entries`: the importmap's whole-file targets and what inline
  module scripts import), and the URLs whose source is walked for further
  imports (`seeds`: those, plus `type="module"` sources and `modulepreload`s).
  """
  @spec modules(String.t()) :: %{
          importmap: %{String.t() => String.t()},
          entries: [String.t()],
          seeds: [String.t()]
        }
  def modules(html) do
    doc = LazyHTML.from_document(html)

    importmap =
      doc
      |> LazyHTML.query(~s(script[type="importmap"]))
      |> Enum.map(&LazyHTML.text/1)
      |> Enum.reduce(%{}, fn json, acc -> Map.merge(acc, importmap_imports(json)) end)

    targets =
      for {specifier, url} <- importmap, not String.ends_with?(specifier, "/"), do: url

    inline =
      for node <- LazyHTML.query(doc, ~s{script[type="module"]:not([src])}),
          specifier <- module_specifiers(LazyHTML.text(node)),
          url = resolve_specifier(specifier, nil, importmap),
          url != nil,
          do: url

    sources =
      (LazyHTML.query(doc, ~s(script[type="module"][src])) |> LazyHTML.attribute("src")) ++
        for node <- LazyHTML.query(doc, "link[href]"),
            rel <- LazyHTML.attribute(node, "rel"),
            "modulepreload" in (rel |> String.downcase() |> String.split()),
            href <- LazyHTML.attribute(node, "href"),
            do: href

    entries = absolute(targets ++ inline)
    %{importmap: importmap, entries: entries, seeds: Enum.uniq(entries ++ absolute(sources))}
  end

  defp importmap_imports(json) do
    case Jason.decode(json) do
      {:ok, %{"imports" => imports}} when is_map(imports) ->
        for {specifier, url} <- imports,
            is_binary(url),
            [absolute] <- [absolute([url])],
            into: %{},
            do: {specifier, absolute}

      _ ->
        %{}
    end
  end

  @doc """
  The specifiers a module's source imports statically, re-exports from, or
  imports dynamically with a string literal, in source order, deduplicated.
  """
  @spec module_specifiers(String.t()) :: [String.t()]
  def module_specifiers(source) do
    [
      ~r/(?:^|[;\s}\)])import\s*(?:[\w$*{},\s]+?\s*from\s*)?["']([^"'\n]+)["']/,
      ~r/(?:^|[;\s}\)])export\s*(?:\*(?:\s*as\s+[\w$]+)?|\{[^}]*\})\s*from\s*["']([^"'\n]+)["']/,
      ~r/(?:^|[^\w$.])import\(\s*["']([^"'\n]+)["']\s*\)/
    ]
    |> Enum.flat_map(&Regex.scan(&1, source, return: :index, capture: :all_but_first))
    |> Enum.map(fn [{at, length}] -> {at, binary_part(source, at, length)} end)
    |> Enum.sort()
    |> Enum.map(&elem(&1, 1))
    |> Enum.uniq()
  end

  @doc """
  Where a module specifier points: a relative one (`./`, `../`, `/`) against
  `base`, a bare one through `importmap` (an exact key, else the longest
  `/`-ending prefix), an absolute one as written if it is on `base`'s origin.
  `nil` for anything it cannot place, or with no `base` for a relative one.
  """
  @spec resolve_specifier(String.t(), String.t() | nil, %{String.t() => String.t()}) ::
          String.t() | nil
  def resolve_specifier(specifier, base, importmap) do
    cond do
      String.match?(specifier, ~r{\A(\./|\.\./|/(?!/))}) ->
        if base, do: base |> URI.merge(specifier) |> URI.to_string() |> keep()

      String.match?(specifier, ~r{\A(https?:)?//}i) ->
        url = keep(specifier)
        if url && (base == nil or origin(url) == origin(base)), do: url

      String.contains?(specifier, ":") ->
        nil

      true ->
        mapped(specifier, importmap)
    end
  rescue
    _ in ArgumentError -> nil
  end

  defp mapped(specifier, importmap) do
    case Map.fetch(importmap, specifier) do
      {:ok, url} ->
        url

      :error ->
        importmap
        |> Enum.filter(fn {prefix, _} ->
          String.ends_with?(prefix, "/") and String.starts_with?(specifier, prefix)
        end)
        |> Enum.max_by(fn {prefix, _} -> byte_size(prefix) end, fn -> nil end)
        |> case do
          nil -> nil
          {prefix, url} -> url <> String.replace_prefix(specifier, prefix, "")
        end
    end
  end

  defp keep(url), do: url |> List.wrap() |> absolute() |> List.first()

  defp origin(url) do
    %URI{scheme: scheme, host: host, port: port} = URI.parse(url)
    {scheme && String.downcase(scheme), host && String.downcase(host), port}
  end

  # Breadth first from the fetched seeds, one level per round, until the
  # depth, the module cap or the budget runs out.
  defp crawl(seeds, importmap, seen, deadline, opts) do
    walk(seeds, seen, 1, Keyword.get(opts, :max_modules, @max_modules), [], %{
      importmap: importmap,
      deadline: deadline,
      opts: opts
    })
  end

  defp walk([], _seen, _depth, _room, acc, _ctx), do: acc

  defp walk(_level, _seen, depth, room, acc, _ctx) when depth > @module_depth or room <= 0,
    do: acc

  defp walk(level, seen, depth, room, acc, ctx) do
    urls =
      level
      |> Enum.flat_map(fn {url, {:ok, response}} ->
        response.body
        |> module_specifiers()
        |> Enum.map(&resolve_specifier(&1, url, ctx.importmap))
      end)
      |> Enum.reject(&(is_nil(&1) or MapSet.member?(seen, &1)))
      |> Enum.uniq()
      |> Enum.take(room)

    fetched = fetch_all(urls, ctx.deadline, ctx.opts)
    modules = Enum.filter(fetched, fn {_url, result} -> script?(result) end)
    seen = Enum.into(urls, seen)
    walk(modules, seen, depth + 1, room - length(urls), acc ++ fetched, ctx)
  end

  @doc """
  The `url(...)` and `@import` targets of a stylesheet, resolved against the
  stylesheet's own URL. `data:` URIs and fragments-only references are left out.
  """
  @spec stylesheet_urls(String.t(), String.t()) :: [String.t()]
  def stylesheet_urls(css, base) do
    base = URI.parse(base)

    (css_imports(css) ++ css_urls(css))
    |> Enum.reject(&(String.starts_with?(&1, "data:") or String.starts_with?(&1, "#")))
    |> Enum.map(&(base |> URI.merge(&1) |> URI.to_string()))
    |> absolute()
  rescue
    # `URI.merge/2` raises on a base it cannot use; a stylesheet whose own URL
    # is that strange yields nothing further rather than failing the render.
    _ in ArgumentError -> []
  end

  defp css_urls(css) do
    ~r/url\(\s*(?:"([^"]*)"|'([^']*)'|([^)"'\s]*))\s*\)/i
    |> Regex.scan(css)
    |> Enum.map(&first_group/1)
    |> Enum.reject(&(&1 == ""))
  end

  # `@import "x"` and `@import url(x)`; the second form is also a `url(...)`,
  # and the dedupe in `extract/1` keeps it critical.
  defp css_imports(css) do
    ~r/@import\s+(?:url\(\s*)?(?:"([^"]+)"|'([^']+)'|([^)"'\s;]+))/i
    |> Regex.scan(css)
    |> Enum.map(&first_group/1)
    |> Enum.reject(&(&1 == ""))
  end

  defp first_group([_whole | groups]), do: Enum.find(groups, "", &(&1 != ""))

  # "a.png 1x, b.png 2x". Split on whitespace-then-comma boundaries: a URL may
  # itself contain a comma, a descriptor never does.
  defp srcset(value) do
    value
    |> String.split(~r/,\s+|,(?=\S+\s+\d)/)
    |> Enum.map(fn candidate -> candidate |> String.trim() |> String.split(~r/\s+/) |> hd() end)
  end

  defp absolute(urls) do
    urls
    |> Enum.map(&String.trim/1)
    |> Enum.map(fn
      "//" <> _ = url -> "https:" <> url
      url -> url
    end)
    |> Enum.filter(&String.match?(&1, ~r{\Ahttps?://[^/\s]}i))
    |> Enum.map(&(&1 |> String.split("#", parts: 2) |> hd()))
    |> Enum.uniq()
  end

  defp fetch_all([], _deadline, _opts), do: []

  defp fetch_all(urls, deadline, opts) do
    destination = Keyword.take(opts, [:destination])
    fetch = Keyword.get(opts, :fetch, &Fetch.get(&1, Keyword.merge(&2, destination)))

    per = Keyword.get(opts, :per_resource_ms, @per_resource_ms)
    fetch_opts = [headers: [{"user-agent", @user_agent}, {"accept", "*/*"}]]

    urls
    |> Task.async_stream(
      fn url ->
        # ⚠️ Checked when the task STARTS, so the whole prefetch is bounded by
        # the budget plus one per-resource timeout, however many URLs there are.
        if now() >= deadline, do: {:error, :budget_spent}, else: guarded(fetch, url, fetch_opts)
      end,
      max_concurrency: @concurrency,
      timeout: per,
      on_timeout: :kill_task,
      ordered: true
    )
    |> Enum.zip(urls)
    |> Enum.map(fn
      {{:ok, result}, url} -> {url, result}
      {{:exit, :timeout}, url} -> {url, {:error, :timeout}}
      {{:exit, reason}, url} -> {url, {:error, {:crashed, reason}}}
    end)
  end

  # ⚠️ The stream's tasks are linked to the caller, so a fetch that raises or
  # exits (Req's Finch supervisor down, say) would kill the whole capture
  # instead of becoming one missing resource.
  defp guarded(fetch, url, opts) do
    fetch.(url, opts)
  rescue
    error -> {:error, {:crashed, Exception.message(error)}}
  catch
    :exit, reason -> {:error, {:crashed, reason}}
  end

  defp stylesheet?({:ok, %{status: status, body: body} = response})
       when status in 200..299 and is_binary(body),
       do: content_type(response) =~ "css"

  defp stylesheet?(_result), do: false

  defp script?({:ok, %{status: status, body: body} = response})
       when status in 200..299 and is_binary(body),
       do: content_type(response) =~ ~r/javascript|ecmascript/i

  defp script?(_result), do: false

  defp write(results, dir) do
    {map, failures, _bytes} =
      Enum.reduce(results, {%{}, [], 0}, fn {url, result}, acc ->
        write_one(url, result, dir, acc)
      end)

    {map, Enum.reverse(failures)}
  end

  defp write_one(url, {:ok, %{body: body}}, _dir, {map, failures, bytes})
       when is_binary(body) and bytes + byte_size(body) > @max_total_bytes,
       do: {map, [{url, :total_too_large} | failures], bytes}

  defp write_one(
         url,
         {:ok, %{status: status, body: body} = response},
         dir,
         {map, failures, bytes}
       )
       when is_binary(body) do
    file = "resources/" <> sha256(body)
    File.write!(Path.join(dir, file), body)
    entry = %{file: file, content_type: content_type(response), status: status}
    failures = if status >= 400, do: [{url, {:status, status}} | failures], else: failures
    {Map.put(map, url, entry), failures, bytes + byte_size(body)}
  end

  defp write_one(url, {:error, reason}, _dir, {map, failures, bytes}),
    do: {map, [{url, reason} | failures], bytes}

  defp content_type(%{headers: headers}) do
    Enum.find_value(headers, "application/octet-stream", fn {name, value} ->
      if String.downcase(to_string(name)) == "content-type",
        do: value |> List.wrap() |> List.first() |> to_string()
    end)
  end

  defp notes([], 0, _cap), do: []

  defp notes(failures, dropped, cap) do
    failed =
      case failures do
        [] ->
          []

        _ ->
          listed =
            failures
            |> Enum.take(@listed_in_note)
            |> Enum.map_join("; ", fn {url, reason} -> "#{url} (#{explain(reason)})" end)

          more = length(failures) - @listed_in_note
          tail = if more > 0, do: "; and #{more} more", else: ""

          [
            "#{plural(length(failures), "resource")} could not be fetched and will be missing " <>
              "from the screenshots: #{listed}#{tail}"
          ]
      end

    capped =
      if dropped > 0,
        do: [
          "the document names more than #{cap} external resources; #{dropped} were not fetched"
        ],
        else: []

    failed ++ capped
  end

  @doc false
  # Public so the wording is testable. The designer reads this, so it says
  # what happened in words, not which struct came back.
  @spec explain(term()) :: String.t()
  def explain(%{kind: :address_refused, class: class}), do: "refused: #{class} address"
  def explain(%{kind: :host_unresolvable}), do: "host not found"
  def explain(%{kind: :scheme_refused, scheme: scheme}), do: "refused: #{scheme} scheme"
  def explain(%{kind: :port_refused, port: port}), do: "refused: port #{port}"
  def explain(%{kind: :url_unparseable}), do: "not a valid URL"
  def explain(%{kind: :too_many_redirects}), do: "too many redirects"

  def explain(%{kind: :response_too_large, limit: limit}),
    do: "larger than #{div(limit, 1_000_000)} MB"

  def explain(%{kind: :transport_failed}), do: "could not connect"
  def explain(%{kind: kind}), do: String.replace(to_string(kind), "_", " ")
  def explain({:status, status}), do: "HTTP #{status}"
  def explain(:timeout), do: "timed out"
  def explain(:budget_spent), do: "not attempted: the prefetch ran out of time"
  def explain(:total_too_large), do: "skipped: the page's resources passed 40 MB"
  def explain(_other), do: "failed"

  defp plural(1, noun), do: "1 #{noun}"
  defp plural(n, noun), do: "#{n} #{noun}s"

  defp now, do: System.monotonic_time(:millisecond)

  defp sha256(body), do: :crypto.hash(:sha256, body) |> Base.encode16(case: :lower)
end
