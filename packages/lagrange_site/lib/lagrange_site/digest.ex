defmodule LagrangeSite.Digest do
  @moduledoc """
  Turns a capture's markup and stylesheets into the facts a designer can use,
  instead of the bytes it cannot.

  Scripts are not carried: the designer reimplements behaviour against the
  frameworks the output contract pins, and what the scripts establish arrives
  as the caller's inventory entries. Stylesheets are where the
  design system lives, so a sheet below `#{32_768}` bytes passes through
  untouched; past that it is treated as vendor CSS, and only its tokens,
  breakpoints and typefaces are extracted.

  Markup keeps its structure but loses inline `<svg>` path geometry (replaced
  by a marker, since the icon collection is supplied separately) and inline
  `<script>` bodies (already covered by the inventory). Structure, classes,
  copy and attributes are untouched.

  Nothing here is inference: every line the digest emits is a literal lifted
  out of the source, so a designer reading one is reading the reference, not
  a summary written about it.
  """
  @moduledoc tier: :public

  # Past this many bytes of stylesheet a capture is carrying a vendor bundle,
  # not a design system a person wrote. Under it, verbatim wins.
  @style_verbatim_limit 32_768

  # Caps, so a pathological reference cannot reintroduce the problem this
  # module exists to remove. Each is generous against a real page: a design
  # system rarely declares more than 200 custom properties, and a page with 60
  # distinct event bindings has been described well before the 60th.
  @max_tokens 200
  @max_colors 40
  @max_events 60
  @max_selectors 40
  @max_motion 30
  @max_breakpoints 20
  @max_fonts 12

  @doc """
  The markup section of a designer prompt: the page's structure, without the
  geometry and code that structure merely contains.
  """
  @spec markup(binary() | nil) :: binary()
  def markup(nil), do: "(none carried)"

  def markup(html) when is_binary(html) do
    html
    # ⚠️ Comments first, so the markers this function adds below are not swept
    # away by the sweep meant for the reference's own.
    |> String.replace(~r/<!--.*?-->/s, "")
    # ⚠️ The element survives, only its geometry goes: an emptied `<svg>` sends
    # the designer to the supplied collection; a missing one drops the icon.
    |> String.replace(
      ~r/\s(d|points)="[^"]{40,}"/,
      ~S{ \1="(icon geometry omitted -- use the supplied icons)"}
    )
    |> String.replace(
      ~r/<script\b[^>]*>.*?<\/script>/s,
      "<!-- script omitted; what it establishes is in the inventory below -->"
    )
  end

  @doc """
  A page's readable text, for a page the brief links to.

  A reference is read for its design, so `markup/1` keeps the structure. A
  linked page is read for its words -- the menu, the prices, the opening
  hours a redesign has to keep -- so this keeps the words and a little of the
  shape: headings as `#` lines, list items as `- ` lines, one blank line
  between blocks, and a link's target beside its text. Scripts, styles and
  inline SVG go, and so does everything in `<head>` but the title.
  """
  @spec text(binary()) :: binary()
  def text(html) when is_binary(html) do
    document = LazyHTML.from_document(html)

    title =
      document |> LazyHTML.query("head title") |> LazyHTML.text() |> squish()

    body =
      document
      |> LazyHTML.query("body")
      |> LazyHTML.to_tree()
      |> readable()
      |> IO.iodata_to_binary()
      |> tidy()

    case title do
      "" -> body
      title -> "# " <> title <> "\n\n" <> body
    end
  end

  @unread ~w(script style noscript template svg iframe canvas object head button select)
  @blocks ~w(p div section article header footer main nav aside ul ol table tr
             blockquote pre figure figcaption dl dt dd form address details summary
             hr body)

  defp readable(nodes) when is_list(nodes), do: Enum.map(nodes, &readable/1)
  defp readable(text) when is_binary(text), do: squish_inline(text)
  defp readable({:comment, _comment}), do: []
  defp readable({tag, _attrs, _children}) when tag in @unread, do: []
  defp readable({"br", _attrs, _children}), do: "\n"
  defp readable({"li", _attrs, children}), do: ["\n- ", readable(children), "\n"]
  defp readable({"td", _attrs, children}), do: [readable(children), " | "]
  defp readable({"th", _attrs, children}), do: [readable(children), " | "]

  defp readable({<<"h", level>>, _attrs, children}) when level in ?1..?6,
    do: ["\n\n", String.duplicate("#", level - ?0), " ", readable(children), "\n\n"]

  defp readable({"a", attrs, children}) do
    case List.keyfind(attrs, "href", 0) do
      {"href", "http" <> _rest = href} -> [readable(children), " (", href, ")"]
      _other -> readable(children)
    end
  end

  defp readable({tag, _attrs, children}) when tag in @blocks,
    do: ["\n\n", readable(children), "\n\n"]

  defp readable({_tag, _attrs, children}), do: readable(children)

  defp squish(text), do: text |> String.replace(~r/\s+/u, " ") |> String.trim()
  defp squish_inline(text), do: String.replace(text, ~r/\s+/u, " ")

  defp tidy(text) do
    text
    |> String.split("\n")
    |> Enum.map_join("\n", &String.trim/1)
    |> String.replace(~r/\n{3,}/, "\n\n")
    |> String.trim()
  end

  @doc """
  The stylesheet section of a designer prompt.

  Returns the sheets verbatim when they are small enough to read, and a token /
  breakpoint / typeface digest when they are not.
  """
  @spec styles([binary()] | nil) :: binary()
  def styles(sheets) do
    sheets = normalise(sheets)
    total = sheets |> Enum.map(&byte_size/1) |> Enum.sum()

    cond do
      sheets == [] -> "(none carried)"
      total <= @style_verbatim_limit -> Enum.join(sheets, "\n\n")
      true -> style_digest(sheets, total)
    end
  end

  @doc """
  The stylesheet total, in bytes, past which `styles/1` digests rather than
  passing the sheets through. Exposed so a caller writing the sheets somewhere
  else can tell whether the digest says anything the sheets do not.
  """
  @spec style_verbatim_limit() :: pos_integer()
  def style_verbatim_limit, do: @style_verbatim_limit

  @doc """
  The script section of a designer prompt: what the page *does*, never the code
  that does it.
  """
  @spec scripts([binary()] | nil) :: binary()
  def scripts(sources) do
    sources = normalise(sources)
    total = sources |> Enum.map(&byte_size/1) |> Enum.sum()

    if sources == [] do
      "(none carried)"
    else
      joined = Enum.join(sources, "\n")

      sections =
        [
          {"Events the page binds",
           extract(joined, ~r/addEventListener\(\s*['"]([\w:-]+)['"]/, @max_events)},
          {"Elements it reaches for",
           extract(joined, ~r/querySelector(?:All)?\(\s*['"]([^'"]{1,60})['"]/, @max_selectors)},
          {"Classes it toggles",
           extract(joined, ~r/classList\.\w+\(\s*['"]([^'"]{1,40})['"]/, @max_selectors)},
          {"Timing it uses",
           extract(
             joined,
             ~r/(cubic-bezier\([^)]{1,40}\)|\b\d{2,5}ms\b|\bease-[a-z-]+\b)/,
             @max_motion
           )},
          {"Browser capabilities it observes",
           extract(
             joined,
             ~r/\b(IntersectionObserver|ResizeObserver|MutationObserver|matchMedia|requestAnimationFrame|scrollIntoView|localStorage|history\.pushState|fetch)\b/,
             20
           )}
        ]
        |> Enum.reject(fn {_label, values} -> values == [] end)

      # ⚠️ Said out loud: the designer must know the short list is not the
      # whole script.
      preface =
        "(#{format_bytes(total)} of script was captured and is NOT reproduced here: the " <>
          "output contract pins the frameworks you build against, so reimplement the " <>
          "behaviour below rather than the reference's code. Every line is a literal " <>
          "lifted from that script.)"

      if sections == [] do
        preface <> "\n\nNothing recognisable was extracted from it."
      else
        preface <> "\n" <> Enum.map_join(sections, "", &section/1)
      end
    end
  end

  defp style_digest(sheets, total) do
    joined = Enum.join(sheets, "\n")

    sections =
      [
        {"Design tokens it declares",
         extract(joined, ~r/(--[\w-]{1,40}\s*:\s*[^;{}]{1,80})\s*;/, @max_tokens)},
        {"Colours it uses, in source order",
         extract(
           joined,
           ~r/(#[0-9a-fA-F]{3,8}\b|rgba?\([^)]{1,40}\)|hsla?\([^)]{1,40}\)|oklch\([^)]{1,40}\))/,
           @max_colors
         )},
        {"Typefaces", extract(joined, ~r/font-family\s*:\s*([^;{}]{1,120})/, @max_fonts)},
        {"Breakpoints", extract(joined, ~r/@media\s*([^{]{1,80})/, @max_breakpoints)},
        {"Radii", extract(joined, ~r/border-radius\s*:\s*([^;{}]{1,40})/, 20)},
        {"Motion",
         extract(joined, ~r/(?:transition|animation)\s*:\s*([^;{}]{1,60})/, @max_motion)}
      ]
      |> Enum.reject(fn {_label, values} -> values == [] end)

    preface =
      "(#{format_bytes(total)} of stylesheet was captured -- too much to read, so what " <>
        "follows is every literal declaration extracted from it rather than the sheets " <>
        "themselves. Treat these as the reference's design system.)"

    preface <> "\n" <> Enum.map_join(sections, "", &section/1)
  end

  defp section({label, values}),
    do: "\n#{label}:\n" <> Enum.map_join(values, "\n", &"- #{&1}") <> "\n"

  # ⚠️ Deduplicated but order-preserving. A stylesheet declares its brand
  # colour first and its eleventh grey last, so first-seen order carries
  # information that sorting would throw away.
  defp extract(source, regex, limit) do
    Regex.scan(regex, source)
    |> Enum.map(fn [_whole, captured | _] -> captured |> to_string() |> String.trim() end)
    |> Enum.reject(&(&1 == ""))
    |> Enum.uniq()
    |> Enum.take(limit)
  end

  defp normalise(nil), do: []

  defp normalise(list) when is_list(list),
    do: list |> Enum.filter(&is_binary/1) |> Enum.reject(&(String.trim(&1) == ""))

  defp normalise(value) when is_binary(value), do: normalise([value])

  defp format_bytes(bytes) when bytes < 1024, do: "#{bytes} bytes"
  defp format_bytes(bytes), do: "#{Float.round(bytes / 1024, 1)} KB"
end
