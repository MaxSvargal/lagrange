defmodule LagrangeCanvas.Vocabulary do
  @moduledoc """
  What a person's edit may say, mirroring the inspector.

  - The twelve style and layout ids of `properties.js`' `WRITES`, each mapped
    here to the CSS longhands it writes. `LagrangeCanvas.Fold` reads the
    same map, so what is recordable and what is foldable are one list.
  - The four content properties, `CONTENT`: `text`, `src`, `alt`, `href`.
  - `order`, with the value `up` or `down` (`port.reorder`).
  - `class`, `style` and `token` (`design/FR-314`): the element's whole class
    list, its whole inline style, and one theme variable as `--name: value`.
  - `move`, `remove`, `duplicate` and `content` (`design/FR-313`): a move's
    value is `{"to": identity, "index": integer}`, a removal and a duplicate
    carry no value, and rich content is reduced to the `studio/FR-310`
    allowlist when it is recorded.
  - `insert` (`studio/FR-325`): a new image, valued
    `{"to": identity, "index": integer, "src": path, "alt": text}`.
  - `reverse`, naming the edit it reverses in `reverses_seq`.

  A `src`, alone or in an `insert`, is a project asset's path, `/assets/<id>`
  (`studio/016-FR-063`); `placed_asset/2` reads its id for the caller to check
  it is the design's project's.

  A style value is either empty (the inspector's clear) or admissible under
  `theme.js`' `admissible()`: no URL, import, protocol-relative
  reference or declaration break. The frame refuses those before it posts, so a
  refusal here is a client that bypassed the frame, and the fold never meets
  one.
  """

  @writes %{
    "color" => ["color"],
    "background" => ["background-color"],
    "font-size" => ["font-size"],
    "font-weight" => ["font-weight"],
    "radius" => ["border-radius"],
    "display" => ["display"],
    "direction" => ["flex-direction"],
    "align" => ["align-items"],
    "justify" => ["justify-content"],
    "gap" => ["row-gap", "column-gap"],
    "padding" => ["padding-top", "padding-right", "padding-bottom", "padding-left"],
    "margin" => ["margin-top", "margin-right", "margin-bottom", "margin-left"]
  }

  @content ["text", "src", "alt", "href"]
  @directions ["up", "down"]
  @lists ["class", "style"]
  @structure ["remove", "duplicate"]
  @inline %{
    "strong" => "strong",
    "b" => "strong",
    "em" => "em",
    "i" => "em",
    "u" => "u",
    "s" => "s",
    "strike" => "s",
    "del" => "s",
    "code" => "code",
    "a" => "a",
    "br" => "br"
  }
  @silent ["script", "style", "template", "noscript", "head", "title"]
  @scheme ~r/\A(javascript|vbscript|data):/i
  @asset ~r/\A\/assets\/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})\z/
  @token ~r/\A(--[a-z0-9][a-z0-9-]*)\s*:\s*(.*)\z/s

  # `theme.js`' OUTSIDE, character for character.
  @outside ~r/url\(|@import|image-set\(|expression\(|\/\/|[;{}<>]/i

  @doc "The CSS longhands each style id writes, kebab-case."
  @spec writes() :: %{String.t() => [String.t()]}
  def writes, do: @writes

  @doc "The content properties."
  @spec content() :: [String.t()]
  def content, do: @content

  @doc "Every property a person's edit may name."
  @spec properties() :: [String.t()]
  def properties,
    do:
      Map.keys(@writes) ++
        @content ++
        @structure ++ ["order", "insert", "token", "reverse", "move", "content" | @lists]

  @doc "Whether a style value may be written: empty, or admitted by `theme.js`."
  @spec admissible?(String.t()) :: boolean()
  def admissible?(value) when is_binary(value),
    do: String.trim(value) == "" or not Regex.match?(@outside, value)

  @doc "Whether `(property, value)` is a recordable edit."
  @spec check(String.t(), String.t()) :: :ok | {:error, String.t()}
  def check("order", value) when value in @directions, do: :ok
  def check("order", _value), do: {:error, "an order edit moves up or down"}

  def check("src", value) do
    case asset_id(value) do
      {:ok, _id} -> :ok
      :error -> {:error, "an image is one of the project's assets"}
    end
  end

  def check("insert", value) do
    case insert(value) do
      {:ok, _image} -> :ok
      :error -> {:error, "an insert places one of the project's images in a parent at an index"}
    end
  end

  def check(property, _value) when property in @content, do: :ok
  def check(property, _value) when property in @structure, do: :ok
  def check("content", _value), do: :ok

  def check("move", value) do
    case move(value) do
      {:ok, _to, _index} -> :ok
      :error -> {:error, "a move names the parent it lands in and its index there"}
    end
  end

  def check(property, value) when property in @lists do
    if reduce(property, value) == value,
      do: :ok,
      else: {:error, "the value reaches outside the design"}
  end

  def check("token", value) do
    case token(value) do
      {:ok, _name, _value} -> :ok
      :error -> {:error, "a theme edit names one variable and a value inside the design"}
    end
  end

  def check(property, value) when is_map_key(@writes, property) do
    if admissible?(value), do: :ok, else: {:error, "the value reaches outside the design"}
  end

  def check(_property, _value), do: {:error, "the inspector does not edit this property"}

  @doc """
  A `class` or `style` value without the classes or declarations that reach
  outside the design, the rest kept in order; a `content` value reduced to
  text and the allowlisted inline formats; a removal or duplicate without a
  value. Any other property's value is returned unchanged.
  """
  @spec reduce(String.t(), String.t()) :: String.t()
  def reduce("class", value), do: drop_outside(value, String.split(value), " ")

  def reduce("style", value) do
    declarations = value |> String.split(";") |> Enum.reject(&(String.trim(&1) == ""))
    drop_outside(value, declarations, "; ")
  end

  def reduce("content", value), do: rich_text(value)
  def reduce(property, _value) when property in @structure, do: ""
  def reduce(_property, value), do: value

  @doc """
  Markup reduced to text, line breaks and `strong`, `em`, `u`, `s`, `code` and
  `a[href]`. Every other element is replaced by its text; `b`, `i`, `strike`
  and `del` take their allowlisted names.
  """
  @spec rich_text(String.t()) :: String.t()
  def rich_text(value) when is_binary(value) do
    value
    |> LazyHTML.from_fragment()
    |> LazyHTML.to_tree()
    |> Enum.flat_map(&inline/1)
    |> LazyHTML.Tree.to_html()
    |> String.replace("<br/>", "<br>")
  end

  defp inline(text) when is_binary(text), do: [text]
  defp inline({:comment, _text}), do: []
  defp inline({tag, _attrs, _children}) when tag in @silent, do: []
  defp inline({"br", _attrs, _children}), do: [{"br", [], []}]

  defp inline({tag, attrs, children}) do
    kept = Enum.flat_map(children, &inline/1)

    case {Map.get(@inline, tag), href(attrs)} do
      {nil, _href} -> kept
      {"a", nil} -> kept
      {"a", href} -> [{"a", [{"href", href}], kept}]
      {name, _href} -> [{name, [], kept}]
    end
  end

  defp href(attrs) do
    case List.keyfind(attrs, "href", 0) do
      {"href", href} ->
        if Regex.match?(@scheme, String.replace(href, ~r/[\x00-\x20\x7f]/, "")),
          do: nil,
          else: href

      nil ->
        nil
    end
  end

  @doc "A `move` value split into the parent it lands in and its index there."
  @spec move(String.t()) :: {:ok, String.t(), integer()} | :error
  def move(value) when is_binary(value) do
    case Jason.decode(value) do
      {:ok, %{"to" => to, "index" => index}}
      when is_binary(to) and to != "" and is_integer(index) ->
        {:ok, to, index}

      _ ->
        :error
    end
  end

  @doc "The asset an `/assets/<id>` path names."
  @spec asset_id(String.t()) :: {:ok, String.t()} | :error
  def asset_id(path) when is_binary(path) do
    case Regex.run(@asset, path, capture: :all_but_first) do
      [id] -> {:ok, id}
      nil -> :error
    end
  end

  @doc "An `insert` value: the parent, the index there, and the image's `src` and `alt`."
  @spec insert(String.t()) ::
          {:ok, %{to: String.t(), index: integer(), src: String.t(), alt: String.t()}} | :error
  def insert(value) when is_binary(value) do
    with {:ok, %{"to" => to, "index" => index, "src" => src} = image}
         when is_binary(to) and to != "" and is_integer(index) and is_binary(src) <-
           Jason.decode(value),
         alt when is_binary(alt) <- Map.get(image, "alt", ""),
         {:ok, _id} <- asset_id(src) do
      {:ok, %{to: to, index: index, src: src, alt: alt}}
    else
      _ -> :error
    end
  end

  @doc "The asset path a `src` or `insert` edit places, if any."
  @spec placed_asset(String.t(), String.t()) :: {:ok, String.t()} | :none
  def placed_asset("src", value),
    do: with({:ok, id} <- asset_id(value), do: {:ok, id}, else: (_ -> :none))

  def placed_asset("insert", value) do
    with {:ok, %{src: src}} <- insert(value),
         {:ok, id} <- asset_id(src),
         do: {:ok, id},
         else: (_ -> :none)
  end

  def placed_asset(_property, _value), do: :none

  # The value byte for byte when nothing reaches outside, so `check/2` can tell
  # a reduction from a reformatting.
  defp drop_outside(value, parts, separator) do
    case Enum.filter(parts, &admissible?/1) do
      ^parts -> value
      kept -> Enum.map_join(kept, separator, &String.trim/1)
    end
  end

  @doc "A `token` value split into its variable and value, when admissible."
  @spec token(String.t()) :: {:ok, String.t(), String.t()} | :error
  def token(value) when is_binary(value) do
    with [_all, name, typed] <- Regex.run(@token, String.trim(value)),
         typed = String.trim(typed),
         true <- typed != "" and admissible?(typed) do
      {:ok, name, typed}
    else
      _ -> :error
    end
  end
end
