defmodule LagrangeCanvas.Fold do
  @moduledoc """
  A design document with a person's edits applied, in `seq` order; the last
  `kind: :document` edit is the new base.

  The frame applies the same edits live. This is that operation without a DOM,
  for every reader that needs the design as bytes: materialization, page sets,
  a revision's base document.

  With no edits left once reversals cancel, the base comes back unparsed.

  ## Finding the element the frame meant

  The frame's identity is `"<variantId>:<n>"`, the n-th element (from 0) that
  `stack.js` handed to `identity.js`' `stamp`, counted in **token** order. A
  spec tree builder reorders nodes (implied end tags, foster parenting, head
  relocation), so counting elements of LazyHTML's tree would name the wrong
  one. `Scanner` walks the source as `parse5`'s tokenizer and `stack.js` do, and
  marks each counted start tag with `data-lagrange-fold="#<n>"` before the parse.
  An element that already carried `data-lagrange-element` keeps that identity and
  does not advance the count, as in `stamp`.

  An edit that finds no element is skipped and logged.

  ## Classes, inline style and theme values

  A `class` or `style` edit sets that attribute. A `token` edit
  (`--name: value`) is a declaration in the editor's own theme block, the
  `<style data-lagrange-theme>` that `port.js` writes, appended to the body when
  absent. An earlier edit of one of the twelve style ids is written as the class
  `Fold.ClassExpression` finds for it, and only the last such edit of a property
  on an element is folded, since it overrode the ones before.

  ## Structure, rich content and reversals

  Reversals are resolved first: newest to oldest, a reversal that is itself
  reversed does nothing, and any other reversal cancels the row it names. The
  surviving rows are applied in `seq` order. A `move` lands its element among
  the element children of `to` at `index`, clamped to that list; a `remove`
  drops it; a `duplicate` inserts a copy after it whose elements are
  identified `"<variantId>:d<seq>.<k>"`, `k` counting them in document order,
  so a later row can address them and every fold names them alike. `content`
  replaces the children with the recorded markup, which `Vocabulary` already
  reduced to the allowlist; an `insert` lands `"<variantId>:d<seq>.0"`.

  ## Theme binding, simplified

  The frame binds a typed value to a `:root` variable (`theme.js` `bind`). Here:
  a `var(--x)` value is kept, a value equal to a declared `:root` variable
  becomes that variable, and anything else is written as a literal. The
  rendering is the same.

  ## Attribute names

  The marks are `<prefix>-fold`, `<prefix>-element` and `<prefix>-theme`, the
  prefix `config :lagrange_canvas, attribute_prefix:` sets, `data-lagrange` when
  unset. The examples above use the default.
  """
  @moduledoc tier: :public
  require Logger

  alias LagrangeCanvas.Fold.ClassExpression
  alias LagrangeCanvas.Fold.Scanner
  alias LagrangeCanvas.Vocabulary

  @reference ~r/^var\(\s*(--[\w-]+)\s*(?:,[^()]*)?\)$/
  @doctype ~r/\A\s*(<!doctype[^>]*>)/i

  @typedoc "What the fold needs of an edit, as `packages/canvas-editor` records it."
  @type edit :: %{
          required(:seq) => integer(),
          required(:identity) => String.t() | nil,
          required(:property) => String.t() | nil,
          required(:value) => String.t(),
          optional(:kind) => :element | :document,
          optional(atom()) => term()
        }

  @doc """
  The mark `name` takes under the configured prefix: `attribute("fold")` is
  `data-lagrange-fold` by default.
  """
  @spec attribute(String.t()) :: String.t()
  def attribute(name),
    do:
      Keyword.get(Application.get_all_env(:lagrange_canvas), :attribute_prefix, "data-lagrange") <>
        "-" <> name

  @doc """
  `document` with `edits` applied in `seq` order, whatever order they are
  given in. `variant_id` is the prefix the frame stamped identities with.
  """
  @spec fold(String.t(), [edit()], String.t()) :: String.t()
  def fold(document, [], _variant_id) when is_binary(document), do: document

  def fold(document, edits, variant_id) when is_binary(document) and is_list(edits) do
    document |> applied(edits, variant_id) |> elem(0)
  end

  @doc """
  The seqs of `edits` that found no element in `document`, in `seq` order.
  """
  @spec missed(String.t(), [edit()], String.t()) :: [integer()]
  def missed(document, edits, variant_id) when is_binary(document) and is_list(edits) do
    document |> applied(edits, variant_id) |> elem(1)
  end

  defp applied(document, [], _variant_id), do: {document, []}

  defp applied(document, edits, variant_id) do
    {base, kept} = edits |> Enum.sort_by(& &1.seq) |> surviving() |> rebased(document)

    case kept do
      [] -> {base, []}
      kept -> folded(base, kept, variant_id)
    end
  end

  # The last `:document` edit is the new base; the edits before it are inside
  # the source it carries (`S3`).
  defp rebased(edits, document) do
    case Enum.find_index(Enum.reverse(edits), &(Map.get(&1, :kind) == :document)) do
      nil ->
        {document, edits}

      from_end ->
        {_subsumed, [reset | after_reset]} = Enum.split(edits, length(edits) - 1 - from_end)
        {reset.value, after_reset}
    end
  end

  defp folded(document, edits, variant_id) do
    tree =
      document
      |> Scanner.mark()
      |> LazyHTML.from_document()
      |> LazyHTML.to_tree()

    context = %{tokens: tokens(tree), theme: theme(tree)}

    {tree, missed} =
      edits
      |> last_style_edits()
      |> Enum.reduce({tree, []}, fn edit, {tree, missed} ->
        case apply_one(tree, edit, variant_id, context) do
          {:skipped, tree} -> {tree, [edit.seq | missed]}
          tree -> {tree, missed}
        end
      end)

    html = tree |> strip() |> LazyHTML.Tree.to_html() |> with_doctype(document)
    {html, Enum.reverse(missed)}
  end

  defp apply_one(tree, %{property: "token", value: value}, _variant_id, _context) do
    case Vocabulary.token(value) do
      {:ok, name, typed} -> put_token(tree, name, typed)
      :error -> tree
    end
  end

  defp apply_one(tree, %{property: "move"} = edit, variant_id, _context) do
    with {:ok, to, index} <- Vocabulary.move(edit.value),
         {:ok, node, rest} <- take(tree, key(edit.identity, variant_id)),
         {:ok, tree} <- edit_list(rest, key(to, variant_id), land(node, index)) do
      tree
    else
      _ -> skipped(tree, edit)
    end
  end

  defp apply_one(tree, %{property: "insert"} = edit, variant_id, _context) do
    with {:ok, image} <- Vocabulary.insert(edit.value),
         node = image(image, "#{variant_id}:d#{edit.seq}.0"),
         {:ok, tree} <- edit_list(tree, key(image.to, variant_id), land(node, image.index)) do
      tree
    else
      _ -> skipped(tree, edit)
    end
  end

  defp apply_one(tree, edit, variant_id, context) do
    key = key(edit.identity, variant_id)

    case edit_list(tree, key, operation(edit, variant_id, context)) do
      {:ok, tree} -> tree
      :miss -> skipped(tree, edit)
    end
  end

  defp skipped(tree, edit) do
    Logger.warning(
      "design fold skipped edit #{edit.seq}: no element #{inspect(edit.identity)} " <>
        "for #{inspect(edit.property)}"
    )

    {:skipped, tree}
  end

  # The rows left once every reversal has cancelled the row it names, newest
  # first, so a reversed reversal cancels nothing. Reversals themselves go.
  defp surviving(edits) do
    cancelled =
      edits
      |> Enum.reverse()
      |> Enum.reduce(MapSet.new(), fn edit, cancelled ->
        reverses = Map.get(edit, :reverses_seq)

        if edit.property == "reverse" and is_integer(reverses) and
             not MapSet.member?(cancelled, edit.seq),
           do: MapSet.put(cancelled, reverses),
           else: cancelled
      end)

    Enum.reject(edits, &(&1.property == "reverse" or MapSet.member?(cancelled, &1.seq)))
  end

  # `"<variant_id>:<n>"` is the n-th stamped element; anything else is a
  # `data-lagrange-element` value the document already carried.
  defp key(identity, variant_id) do
    prefix = variant_id <> ":"

    with ^prefix <> n <- identity,
         {count, ""} <- Integer.parse(n) do
      {:marker, "#" <> Integer.to_string(count)}
    else
      _ -> {:element, identity}
    end
  end

  # ── operations: each takes the sibling list and the target's index ──────────

  defp operation(%{property: "remove"}, _variant_id, _context) do
    fn nodes, index -> {:ok, List.delete_at(nodes, index)} end
  end

  defp operation(%{property: "duplicate", seq: seq}, variant_id, _context) do
    fn nodes, index ->
      copy = identified(Enum.at(nodes, index), "#{variant_id}:d#{seq}.")
      {:ok, List.insert_at(nodes, index + 1, copy)}
    end
  end

  defp operation(%{property: "content", value: value}, _variant_id, _context) do
    children = value |> LazyHTML.from_fragment() |> LazyHTML.to_tree()
    on_element(fn {tag, attrs, _children} -> {tag, attrs, children} end)
  end

  defp operation(edit, _variant_id, context), do: change(edit, context)

  defp change(%{property: "order", value: "up"}, _context) do
    fn nodes, index ->
      case previous_element(nodes, index) do
        nil -> :miss
        before -> {:ok, move(nodes, index, before)}
      end
    end
  end

  defp change(%{property: "order", value: "down"}, _context) do
    fn nodes, index ->
      case next_element(nodes, index) do
        nil -> :miss
        after_index -> {:ok, move(nodes, after_index, index)}
      end
    end
  end

  defp change(%{property: "text", value: value}, _context) do
    on_element(fn {tag, attrs, _children} -> {tag, attrs, [value]} end)
  end

  defp change(%{property: property, value: value}, _context)
       when property in ["class", "style"] do
    on_element(fn {tag, attrs, children} ->
      {tag, put_or_drop(attrs, property, value), children}
    end)
  end

  defp change(%{property: property, value: value}, context) do
    case Map.fetch(Vocabulary.writes(), property) do
      {:ok, longhands} ->
        on_element(fn {tag, attrs, children} ->
          {tag, legacy_style(attrs, property, longhands, value, context), children}
        end)

      :error ->
        on_element(fn {tag, attrs, children} ->
          {tag, put_attr(attrs, property, value), children}
        end)
    end
  end

  # `node` placed among `to`'s children before its `index`-th element child,
  # or after the last when `index` runs past them.
  defp land(node, index) do
    fn nodes, at ->
      {tag, attrs, children} = Enum.at(nodes, at)

      positions =
        for {child, position} <- Enum.with_index(children), element?(child), do: position

      position = Enum.at(positions, max(index, 0), length(children))
      {:ok, List.replace_at(nodes, at, {tag, attrs, List.insert_at(children, position, node)})}
    end
  end

  defp image(%{src: src, alt: alt}, identity),
    do:
      {"img", [{"src", src}, {"alt", alt}, {"loading", "lazy"}, {attribute("element"), identity}],
       []}

  # The copy's elements, in document order, take `prefix <> k`; the fold
  # marker stays with the original.
  defp identified(node, prefix) do
    {[copy], _count} = number([node], prefix, 0)
    copy
  end

  defp number(nodes, prefix, k) do
    Enum.map_reduce(nodes, k, fn
      {tag, attrs, children}, k when is_binary(tag) ->
        attrs =
          attrs
          |> List.keydelete(attribute("fold"), 0)
          |> put_attr(attribute("element"), prefix <> Integer.to_string(k))

        {children, next} = number(children, prefix, k + 1)
        {{tag, attrs, children}, next}

      other, k ->
        {other, k}
    end)
  end

  # The element `key` names, and the tree without it.
  defp take(tree, key) do
    with {:ok, node} <- find(tree, key),
         {:ok, rest} <-
           edit_list(tree, key, fn nodes, index -> {:ok, List.delete_at(nodes, index)} end) do
      {:ok, node, rest}
    end
  end

  defp find(nodes, key) do
    Enum.find_value(nodes, :miss, fn
      {tag, _attrs, children} = node when is_binary(tag) ->
        cond do
          matches?(node, key) -> {:ok, node}
          match?({:ok, _}, found = find(children, key)) -> found
          true -> nil
        end

      _node ->
        nil
    end)
  end

  defp on_element(fun) do
    fn nodes, index -> {:ok, List.update_at(nodes, index, fun)} end
  end

  # `port.reorder`: `up` is `insertBefore(element, previousElementSibling)`,
  # `down` is `insertBefore(nextElementSibling, element)`. Both move the node at
  # `from` to sit immediately before the node at `to`.
  defp move(nodes, from, to) do
    {node, rest} = List.pop_at(nodes, from)
    to = if from < to, do: to - 1, else: to
    List.insert_at(rest, to, node)
  end

  defp previous_element(nodes, index) do
    nodes
    |> Enum.take(index)
    |> Enum.with_index()
    |> Enum.reverse()
    |> Enum.find_value(fn {node, i} -> element?(node) && i end)
  end

  defp next_element(nodes, index) do
    nodes
    |> Enum.with_index()
    |> Enum.drop(index + 1)
    |> Enum.find_value(fn {node, i} -> element?(node) && i end)
  end

  defp element?({tag, _attrs, _children}) when is_binary(tag), do: true
  defp element?(_node), do: false

  # ── finding the target ──────────────────────────────────────────────────────

  # The first sibling list holding a matching element, depth first in document
  # order, gets `op`. `:miss` when none does, or when `op` itself cannot apply
  # (an `up` on a first child), which is the frame's refusal too.
  defp edit_list(nodes, key, op) do
    case Enum.find_index(nodes, &matches?(&1, key)) do
      nil -> descend(nodes, key, op, [])
      index -> op.(nodes, index)
    end
  end

  defp descend([], _key, _op, _seen), do: :miss

  defp descend([{tag, attrs, children} = node | rest], key, op, seen) when is_binary(tag) do
    case edit_list(children, key, op) do
      {:ok, children} -> {:ok, Enum.reverse(seen, [{tag, attrs, children} | rest])}
      :miss -> descend(rest, key, op, [node | seen])
    end
  end

  defp descend([node | rest], key, op, seen), do: descend(rest, key, op, [node | seen])

  defp matches?({tag, attrs, _children}, {:marker, marker}) when is_binary(tag),
    do: List.keyfind(attrs, attribute("fold"), 0) == {attribute("fold"), marker}

  defp matches?({tag, attrs, _children}, {:element, identity}) when is_binary(tag),
    do: List.keyfind(attrs, attribute("element"), 0) == {attribute("element"), identity}

  defp matches?(_node, _key), do: false

  # ── attributes and style ────────────────────────────────────────────────────

  defp legacy_style(attrs, property, longhands, value, context) do
    {"class", classes} = List.keyfind(attrs, "class", 0, {"class", ""})
    bound = bind(value, context.tokens)

    case ClassExpression.express(property, bound, classes, context.theme) do
      {:ok, expressed} -> attrs |> put_attr("class", expressed) |> style(longhands, "")
      :inline -> style(attrs, longhands, bound)
    end
  end

  # Of the edits to one style id on one element between two duplicates, only
  # the last is kept: it overrode the earlier ones whole, and expressing each
  # as a class in turn would see the class an earlier one placed as the
  # element's own. A duplicate copies what the element carries then.
  defp last_style_edits(edits) do
    writes = Vocabulary.writes()

    keyed =
      edits
      |> Enum.with_index()
      |> Enum.map_reduce(0, fn {edit, index}, copies ->
        copies = if edit.property == "duplicate", do: copies + 1, else: copies
        {{edit, index, {edit.identity, edit.property, copies}}, copies}
      end)
      |> elem(0)

    last =
      for {edit, index, key} <- keyed,
          is_map_key(writes, edit.property),
          into: %{},
          do: {key, index}

    for {edit, index, key} <- keyed,
        not is_map_key(writes, edit.property) or last[key] == index,
        do: edit
  end

  defp put_or_drop(attrs, name, value) do
    if String.trim(value) == "",
      do: List.keydelete(attrs, name, 0),
      else: put_attr(attrs, name, value)
  end

  defp put_attr(attrs, name, value) do
    if List.keymember?(attrs, name, 0),
      do: List.keyreplace(attrs, name, 0, {name, value}),
      else: attrs ++ [{name, value}]
  end

  defp style(attrs, longhands, value) do
    kept =
      attrs
      |> List.keyfind("style", 0, {"style", ""})
      |> elem(1)
      |> declarations()
      |> Enum.reject(fn {property, _value} -> property in longhands end)

    written = if value == "", do: [], else: Enum.map(longhands, &{&1, value})

    case kept ++ written do
      [] -> List.keydelete(attrs, "style", 0)
      all -> put_attr(attrs, "style", serialize(all))
    end
  end

  defp declarations(style) do
    style
    |> String.split(";")
    |> Enum.flat_map(fn declaration ->
      case String.split(declaration, ":", parts: 2) do
        [property, value] when property != "" ->
          [{property |> String.trim() |> String.downcase(), String.trim(value)}]

        _blank ->
          []
      end
    end)
  end

  defp serialize(declarations),
    do: Enum.map_join(declarations, " ", fn {property, value} -> "#{property}: #{value};" end)

  # `theme.js` `bind`, without minting: keep a reference, reuse a declared
  # variable of equal value, else the literal.
  defp bind(value, tokens) do
    typed = String.trim(value)

    cond do
      typed == "" -> ""
      Regex.match?(@reference, typed) -> typed
      name = Map.get(tokens, normal(typed)) -> "var(#{name})"
      true -> typed
    end
  end

  # `:root` custom properties declared in the document's stylesheets, keyed by
  # normalized value; the first declaration of a value wins, as `bind`'s `find`.
  defp tokens(tree) do
    tree
    |> style_texts()
    |> Enum.flat_map(&root_declarations/1)
    |> Enum.reduce(%{}, fn {name, value}, acc -> Map.put_new(acc, normal(value), name) end)
  end

  defp root_declarations(css) do
    ~r/:root\s*\{([^}]*)\}/
    |> Regex.scan(css, capture: :all_but_first)
    |> Enum.flat_map(fn [body] -> Regex.scan(~r/(--[\w-]+)\s*:\s*([^;]+)/, body) end)
    |> Enum.map(fn [_all, name, value] -> {name, String.trim(value)} end)
  end

  defp normal(value),
    do: value |> String.trim() |> String.replace(~r/\s+/, " ") |> String.downcase()

  # The variables a design's own stylesheets declare, without the leading `--`.
  defp theme(tree) do
    tree
    |> style_texts()
    |> Enum.flat_map(&Regex.scan(~r/--([\w-]+)\s*:/, &1, capture: :all_but_first))
    |> List.flatten()
    |> MapSet.new()
  end

  defp style_texts(tree) do
    tree
    |> LazyHTML.Tree.prereduce([], fn
      {"style", _attrs, children}, acc -> [Enum.join(Enum.filter(children, &is_binary/1)) | acc]
      _node, acc -> acc
    end)
    |> Enum.reverse()
  end

  # ── the editor's theme block ────────────────────────────────────────────────

  defp put_token(tree, name, value) do
    case update_theme_block(tree, name, value) do
      {:ok, tree} ->
        tree

      :miss ->
        append_to_body(
          tree,
          {"style", [{attribute("theme"), ""}], [theme_css(%{name => value}, [name])]}
        )
    end
  end

  defp update_theme_block(nodes, name, value) do
    Enum.reduce_while(Enum.with_index(nodes), :miss, fn
      {{"style", attrs, children}, index}, :miss ->
        if List.keymember?(attrs, attribute("theme"), 0) do
          {declared, order} = theme_declarations(Enum.join(Enum.filter(children, &is_binary/1)))
          order = if Map.has_key?(declared, name), do: order, else: order ++ [name]
          css = theme_css(Map.put(declared, name, value), order)
          {:halt, {:ok, List.replace_at(nodes, index, {"style", attrs, [css]})}}
        else
          {:cont, :miss}
        end

      {{tag, attrs, children}, index}, :miss when is_binary(tag) ->
        case update_theme_block(children, name, value) do
          {:ok, children} -> {:halt, {:ok, List.replace_at(nodes, index, {tag, attrs, children})}}
          :miss -> {:cont, :miss}
        end

      _node, :miss ->
        {:cont, :miss}
    end)
  end

  defp theme_declarations(css) do
    pairs =
      ~r/(--[\w-]+)\s*:\s*([^;}]+)/
      |> Regex.scan(css, capture: :all_but_first)
      |> Enum.map(fn [name, value] -> {name, String.trim(value)} end)

    {Map.new(pairs), pairs |> Enum.map(&elem(&1, 0)) |> Enum.uniq()}
  end

  # `port.js`' `documentTheme` `write`, byte for byte.
  defp theme_css(declared, order),
    do: ":root { " <> Enum.map_join(order, " ", &"#{&1}: #{declared[&1]};") <> " }"

  defp append_to_body(tree, node) do
    case append_to(tree, "body", node) do
      {:ok, tree} -> tree
      :miss -> tree ++ [node]
    end
  end

  defp append_to(nodes, target, node) do
    Enum.reduce_while(Enum.with_index(nodes), :miss, fn
      {{^target, attrs, children}, index}, :miss ->
        {:halt, {:ok, List.replace_at(nodes, index, {target, attrs, children ++ [node]})}}

      {{tag, attrs, children}, index}, :miss when is_binary(tag) ->
        case append_to(children, target, node) do
          {:ok, children} -> {:halt, {:ok, List.replace_at(nodes, index, {tag, attrs, children})}}
          :miss -> {:cont, :miss}
        end

      _node, :miss ->
        {:cont, :miss}
    end)
  end

  # ── leaving no trace ────────────────────────────────────────────────────────

  defp strip(tree) do
    LazyHTML.Tree.postwalk(tree, fn
      {tag, attrs, children} when is_binary(tag) ->
        {tag, List.keydelete(attrs, attribute("fold"), 0), children}

      node ->
        node
    end)
  end

  # LazyHTML's tree has no doctype node, and a document without one renders in
  # quirks mode. The original's own doctype is carried over verbatim.
  defp with_doctype(html, document) do
    case Regex.run(@doctype, document, capture: :all_but_first) do
      [doctype] -> doctype <> html
      nil -> html
    end
  end
end
