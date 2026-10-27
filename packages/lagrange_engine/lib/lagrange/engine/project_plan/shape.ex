defmodule Lagrange.Engine.ProjectPlan.Shape do
  @moduledoc """
  The project plan's schema, as data, and its one reader (`agents/FR-266`,
  `agents/FR-271`).

  A plan is a map of parts, and every part is a list of items. Every item
  carries:

  - `key` -- matches `^[a-z][a-z0-9_]{0,39}$`, unique within its part, and
    stable across revisions;
  - `label` -- the person's voice: their language, no jargon, no file paths;
  - `detail` -- the engineers' voice, never shown to the person;
  - the fields of its part's own, where it has them: a page's `purpose`, a
    feature's `pages` (page keys), or an acceptance note's `check` and the
    page and feature keys it `concerns`.

  `normalise/1` is the only reader: it keeps what fits and lists what it
  dropped with why, so a broken item never fails the plan around it.
  `contract_shape/0` gives the planner's `OutputContract` its `plan` key from
  the same schema, so the prompt and the reader cannot disagree.

  Not a JSON Schema file: the rules that matter (unique keys, a label with no
  file path) are not schema rules.
  """

  alias Lagrange.Engine.Digest

  @parts ~w(goal audience pages features data build directions acceptance)

  # The fields a part's items carry beyond the two voices, and their kind.
  # An acceptance note's `concerns` names the page and feature keys it is
  # about, so a note on a dropped page is skipped (`agents/FR-270`).
  @own %{
    "pages" => [{"purpose", :text}],
    "features" => [{"pages", :keys}],
    "acceptance" => [{"check", :text}, {"concerns", :keys}]
  }

  @marked ~w(pages features)

  @key ~r/^[a-z][a-z0-9_]{0,39}$/

  # A path with a directory and an extension, such as lib/app/page.ex or /src/a.js.
  @file_path ~r"[\w.-]*/[\w./-]*\.[A-Za-z]{1,5}\b"

  @type item :: %{optional(String.t()) => String.t() | [String.t()]}
  @type plan :: %{String.t() => [item()]}
  @type dropped :: %{String.t() => term()}

  @doc "The plan's parts, in the order the person reads them."
  @spec parts() :: [String.t()]
  def parts, do: @parts

  @doc "A plan with every part and no item."
  @spec empty() :: plan()
  def empty, do: Map.new(@parts, &{&1, []})

  @doc "Whether a normalised plan holds any item at all."
  @spec items?(map()) :: boolean()
  def items?(plan) when is_map(plan), do: Enum.any?(@parts, &(Map.get(plan, &1, []) != []))

  @doc """
  Reads a plan as a model wrote it. Returns `{plan, dropped}`: the plan
  holds every part, each a list of valid items with only known fields;
  `dropped` lists each item left out, with its part and why.

  Every input item is either kept or dropped, never both and never lost.
  Idempotent: a normalised plan normalises to itself with nothing dropped.
  """
  @spec normalise(term()) :: {plan(), [dropped()]}
  def normalise(raw) when is_map(raw) do
    raw = Map.new(raw, fn {part, value} -> {to_string(part), value} end)

    Enum.reduce(@parts, {empty(), []}, fn part, {plan, dropped} ->
      {kept, gone} = part_items(part, Map.get(raw, part))
      {Map.put(plan, part, kept), dropped ++ gone}
    end)
  end

  def normalise(raw), do: {empty(), [%{"part" => nil, "item" => raw, "reason" => "not_a_plan"}]}

  defp part_items(_part, nil), do: {[], []}
  defp part_items(part, %{} = one), do: part_items(part, [one])

  defp part_items(part, items) when is_list(items) do
    {kept, dropped, _seen} =
      Enum.reduce(items, {[], [], MapSet.new()}, fn item, {kept, dropped, seen} ->
        case item(part, item) do
          {:ok, %{"key" => key} = clean} ->
            if MapSet.member?(seen, key),
              do: {kept, [drop(part, item, "duplicate_key") | dropped], seen},
              else: {[clean | kept], dropped, MapSet.put(seen, key)}

          {:error, reason} ->
            {kept, [drop(part, item, reason) | dropped], seen}
        end
      end)

    {Enum.reverse(kept), Enum.reverse(dropped)}
  end

  defp part_items(part, other), do: {[], [drop(part, other, "not_a_list")]}

  defp drop(part, item, reason), do: %{"part" => part, "item" => item, "reason" => reason}

  defp item(part, %{} = item) do
    item = Map.new(item, fn {field, value} -> {to_string(field), value} end)

    with {:ok, key} <- key(item["key"]),
         {:ok, label} <- label(item["label"]) do
      clean =
        %{"key" => key, "label" => label}
        |> put_text("detail", item["detail"])
        |> put_own(Map.get(@own, part, []), item)
        |> put_mark(part, item)

      {:ok, clean}
    end
  end

  defp item(_part, _item), do: {:error, "not_an_item"}

  defp key(key) when is_binary(key) do
    if Regex.match?(@key, key), do: {:ok, key}, else: {:error, "invalid_key"}
  end

  defp key(_key), do: {:error, "no_key"}

  defp label(label) when is_binary(label) do
    label = String.trim(label)

    cond do
      label == "" -> {:error, "no_label"}
      Regex.match?(@file_path, label) -> {:error, "label_names_a_file"}
      true -> {:ok, label}
    end
  end

  defp label(_label), do: {:error, "no_label"}

  defp put_text(item, field, text) when is_binary(text) do
    case String.trim(text) do
      "" -> item
      text -> Map.put(item, field, text)
    end
  end

  defp put_text(item, _field, _text), do: item

  defp put_own(item, fields, raw) when is_list(fields),
    do: Enum.reduce(fields, item, &put_own(&2, &1, raw))

  defp put_own(item, {field, :text}, raw), do: put_text(item, field, raw[field])

  defp put_own(item, {field, :keys}, raw) do
    case raw[field] do
      keys when is_list(keys) ->
        Map.put(
          item,
          field,
          keys |> Enum.filter(&(is_binary(&1) and Regex.match?(@key, &1))) |> Enum.uniq()
        )

      _absent ->
        item
    end
  end

  defp put_mark(item, part, raw) when part in @marked,
    do: put_text(item, "dropped", raw["dropped"])

  defp put_mark(item, _part, _raw), do: item

  @doc """
  Whether a page or feature was dropped by a revision (`agents/FR-274`): it
  keeps its key and carries `"dropped"`, the reason.
  """
  @spec dropped?(item()) :: boolean()
  def dropped?(item), do: is_binary(item["dropped"])

  @doc """
  A page's plan key from its path (`agents/FR-274`): `/gallery-wall` is
  `gallery_wall`, `/` is `home`.
  """
  @spec key_for_path(String.t()) :: String.t()
  def key_for_path(path) when is_binary(path) do
    slug =
      path
      |> String.split(["?", "#"], parts: 2)
      |> hd()
      |> String.trim("/")
      |> String.downcase()
      |> String.replace(~r/[^a-z0-9]+/, "_")
      |> String.trim("_")

    slug =
      cond do
        slug == "" -> "home"
        Regex.match?(~r/^[a-z]/, slug) -> slug
        true -> "page_" <> slug
      end

    slug |> String.slice(0, 40) |> String.trim_trailing("_")
  end

  @doc "The plan key a page the person collected is kept under."
  @spec collected_key(map()) :: String.t()
  def collected_key(page) do
    path = page["path"] || page[:path] || "/"
    page["plan_key"] || page[:plan_key] || key_for_path(path)
  end

  @doc """
  The plan's digest (`Lagrange.Engine.Digest.canonical/1`): equal for equal
  plans, whatever order their maps were built in.
  """
  @spec digest(plan()) :: String.t()
  def digest(plan), do: Digest.canonical(plan)

  @doc """
  The `plan` key of the planner's reply, for `OutputContract.new/1`.
  """
  @spec contract_shape() :: keyword()
  def contract_shape do
    [name: "plan", required: false, shape: shape_text()]
  end

  defp shape_text do
    parts =
      Enum.map_join(@parts, ",\n   ", fn part ->
        own =
          @own
          |> Map.get(part, [])
          |> Enum.map_join(fn
            {field, :text} -> ~s(, "#{field}": "<#{own_hint(field)}>")
            {"concerns", :keys} -> ~s(, "concerns": ["<page or feature key>", "..."])
            {field, :keys} -> ~s(, "#{field}": ["<page key>", "..."])
          end)

        ~s("#{part}": [{"key": "<#{part} key>", "label": "<#{part_hint(part)}>", ) <>
          ~s("detail": "<for engineers>"#{own}}, "..."])
      end)

    """
    {#{parts}}
     -- the project plan, laid out before anything is designed. Every key
     matches ^[a-z][a-z0-9_]{0,39}$, is unique within its part, and stays the
     same when the plan is revised. Every label is in the person's language,
     with no jargon, identifiers or file paths; the detail is for engineers
     and is never shown to the person. One direction per design lane, each
     different from the others. Each acceptance check is something a test
     can check.\
    """
  end

  defp part_hint("goal"), do: "what the product is for, in one sentence"
  defp part_hint("audience"), do: "who uses it"
  defp part_hint("pages"), do: "a page"
  defp part_hint("features"), do: "a feature and what it does"
  defp part_hint("data"), do: "what the product keeps, in business terms"
  defp part_hint("build"), do: "how the application is built and the catalog items it uses"
  defp part_hint("directions"), do: "one design direction"
  defp part_hint("acceptance"), do: "what must be true for the work to be done"

  defp own_hint("purpose"), do: "what the page is for"
  defp own_hint("check"), do: "how a check tells it holds"
end
