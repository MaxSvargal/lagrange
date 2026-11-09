defmodule LagrangeGen.Plan do
  @moduledoc """
  `.lagrange/plan.json`: the entities, pages, operations, roles and items an
  application is built from, merged by key. An entity's
  `scope` is `public`, `visitor` (the default), `account` or `organization`; `roles` maps a role to `"*"` or the
  operation slugs it may run; `plans` are what the
  application sells, each granting operations and limits.
  A page's `render`, `plain` or `live`, overrides the plan's for that page
  alone. An entity marked `record_page` gets a page per
  record; its `list` is searched, sorted and paged.
  """
  @moduledoc tier: :public

  @path ".lagrange/plan.json"
  @old_path ".axonn/plan.json"
  @keys %{entities: "name", pages: "path", operations: "slug"}
  @order ~w(version render entities pages operations roles plans items skipped)
  @first ~w(name slug path item entity kind table type source title price currency interval)

  defstruct version: 1,
            render: "static",
            entities: [],
            pages: [],
            operations: [],
            roles: %{},
            plans: [],
            items: [],
            skipped: []

  @type entry :: %{String.t() => term()}
  @type t :: %__MODULE__{
          version: pos_integer(),
          render: String.t(),
          entities: [entry()],
          pages: [entry()],
          operations: [entry()],
          roles: %{String.t() => String.t() | [String.t()]},
          plans: [entry()],
          items: [String.t()],
          skipped: [entry()]
        }

  @doc false
  def path, do: @path

  @doc false
  @spec old_path() :: Path.t()
  def old_path, do: @old_path

  @doc "The plan file's text in the current directory, under either name."
  @spec read() :: {:ok, String.t()} | {:error, File.posix()}
  def read do
    with {:error, _absent} <- File.read(@path), do: File.read(@old_path)
  end

  @doc "A plan from its JSON object, string-keyed as `decode!/1` reads it."
  def new(map) when is_map(map) do
    map = stringify(map)

    %__MODULE__{
      version: Map.get(map, "version", 1),
      render: Map.get(map, "render", "static"),
      entities: Map.get(map, "entities", []),
      pages: Map.get(map, "pages", []),
      operations: Map.get(map, "operations", []),
      roles: Map.get(map, "roles") || %{},
      plans: Map.get(map, "plans") || [],
      items: Map.get(map, "items", []),
      skipped: Map.get(map, "skipped", [])
    }
  end

  def decode!(json) when is_binary(json), do: json |> JSON.decode!() |> new()

  @doc "The plan as JSON, one entry per line block, keys in a fixed order."
  def encode(%__MODULE__{} = plan) do
    plan |> to_map() |> pretty(0) |> IO.iodata_to_binary() |> Kernel.<>("\n")
  end

  def to_map(%__MODULE__{} = plan) do
    plan |> Map.from_struct() |> Map.new(fn {key, value} -> {Atom.to_string(key), value} end)
  end

  @doc """
  The plan derived from the design, laid over the recorded one. An entry the
  recorded plan marks `"source": "agent"` is kept as recorded; a design entry
  the design no longer names is dropped; a recorded `table` is never derived
  again.
  """
  def merge(nil, %__MODULE__{} = derived), do: derived

  def merge(%__MODULE__{} = recorded, %__MODULE__{} = derived) do
    merged =
      for {field, key} <- @keys, into: %{} do
        {field, merge_entries(Map.fetch!(recorded, field), Map.fetch!(derived, field), key)}
      end

    struct(
      derived,
      merged
      |> Map.put(:items, Enum.uniq(derived.items ++ recorded.items))
      |> Map.put(:roles, Map.merge(derived.roles, recorded.roles))
      |> Map.put(:plans, upsert(derived.plans, recorded.plans, "name"))
    )
  end

  defp merge_entries(recorded, derived, key) do
    by_key = Map.new(recorded, &{&1[key], &1})

    from_design =
      Enum.map(derived, fn entry ->
        case by_key[entry[key]] do
          %{"source" => "agent"} = kept -> kept
          nil -> entry
          old -> keep_table(entry, old)
        end
      end)

    named = MapSet.new(derived, & &1[key])
    from_agent = Enum.filter(recorded, &(&1["source"] == "agent" and &1[key] not in named))
    from_design ++ from_agent
  end

  defp keep_table(entry, old) do
    Enum.reduce(~w(table scope follows), entry, fn key, entry ->
      case old do
        %{^key => value} when is_binary(value) -> Map.put(entry, key, value)
        _unset -> entry
      end
    end)
  end

  @doc "Adds the Planner's entries, each marked `\"source\": \"agent\"`."
  def patch(%__MODULE__{} = plan, patch) when is_map(patch) do
    patch = stringify(patch)

    plan =
      Enum.reduce(@keys, plan, fn {field, key}, plan ->
        entries =
          patch
          |> Map.get(Atom.to_string(field), [])
          |> Enum.map(&Map.put(&1, "source", "agent"))

        Map.update!(plan, field, &upsert(&1, entries, key))
      end)

    %{
      plan
      | items: Enum.uniq(plan.items ++ Map.get(patch, "items", [])),
        roles: Map.merge(plan.roles, Map.get(patch, "roles") || %{}),
        plans:
          upsert(
            plan.plans,
            patch |> Map.get("plans", []) |> Enum.map(&Map.put(&1, "source", "agent")),
            "name"
          )
    }
  end

  @renders ~w(plain live)

  @doc """
  How the page at `path` is served, `"plain"` or `"live"`: its own `render`,
  else the plan's.
  """
  def page_render(%__MODULE__{} = plan, path) do
    case Enum.find(plan.pages, &(&1["path"] == path)) do
      %{"render" => render} when render in @renders -> render
      _unmarked -> if plan.render == "live", do: "live", else: "plain"
    end
  end

  @doc "The base the page at `path` is built on, `:app` or `:site`."
  def page_base(%__MODULE__{} = plan, path), do: LagrangeApp.Naming.base(page_render(plan, path))

  @doc """
  The plan with each page a web app's plan leaves unmarked and no operation
  submits from marked `plain`: a page that only shows things opens no socket.
  """
  def with_page_renders(%__MODULE__{render: "live"} = plan) do
    submitted = MapSet.new(plan.operations, &(&1["page"] || "/"))

    pages =
      Enum.map(plan.pages, fn page ->
        if Map.has_key?(page, "render") or MapSet.member?(submitted, page["path"]),
          do: page,
          else: Map.put(page, "render", "plain")
      end)

    %{plan | pages: pages}
  end

  def with_page_renders(%__MODULE__{} = plan), do: plan

  @scopes ~w(public visitor account organization)

  @doc "The scopes an entity may have."
  def scopes, do: @scopes

  @doc "An entity entry's scope, `visitor` when it names none it may have."
  def scope(%{"scope" => scope}) when scope in @scopes, do: scope
  def scope(_entity), do: "visitor"

  @doc "The inputs of `operation`, a `belongs_to` relation named by its id column."
  def inputs(entity, operation) do
    links = for %{"kind" => "belongs_to", "name" => link} <- entity["relations"] || [], do: link
    Enum.map(operation["inputs"] || [], &if(&1 in links, do: &1 <> "_id", else: &1))
  end

  @doc """
  The views of an entity's list the scaffold can build,
  each with its address `slug`: the whole list when it names no field, else
  the rows whose true-or-false or choice `field` holds `value`.
  """
  def views(entity) do
    for view <- entity["views"] || [], usable = usable_view(entity, view), do: usable
  end

  @doc """
  How an entity's list is searched, sorted and paged, from
  its `list` entry: `search` and `sort` are `true` or field names, `per_page`
  a row count. Search reads `string` and `text` fields; sort any field. `nil`
  when the list does none of them.
  """
  def list(%{"list" => %{} = list} = entity) do
    fields = for %{"name" => name} = field <- entity["fields"] || [], is_binary(name), do: field
    texts = for %{"type" => type, "name" => name} <- fields, type in ~w(string text), do: name

    shaped = %{
      search: listed(list["search"], texts),
      sort: listed(list["sort"], Enum.map(fields, & &1["name"])),
      per_page: per_page(list["per_page"])
    }

    if shaped == %{search: [], sort: [], per_page: nil}, do: nil, else: shaped
  end

  def list(_entity), do: nil

  defp listed(true, names), do: names
  defp listed(chosen, names) when is_list(chosen), do: Enum.filter(names, &(&1 in chosen))
  defp listed(_none, _names), do: []

  defp per_page(rows) when is_integer(rows) and rows in 1..500, do: rows
  defp per_page(_rows), do: nil

  @doc "The views of an entity the scaffold cannot build, by `views/1`'s rule."
  def unusable_views(entity),
    do: Enum.reject(entity["views"] || [], &usable_view(entity, &1))

  defp usable_view(entity, %{"name" => name} = view) when is_binary(name) and name != "" do
    named = %{"name" => name, "slug" => LagrangeApp.Naming.slug(name)}

    case {view["field"], view_field(entity, view["field"])} do
      {nil, _none} ->
        named

      {_named, nil} ->
        nil

      {field, type} ->
        with value when not is_nil(value) <- view_value(type, view["value"]),
             do: Map.merge(named, %{"field" => field, "value" => value})
    end
  end

  defp usable_view(_entity, _view), do: nil

  defp view_field(entity, name) do
    Enum.find_value(entity["fields"] || [], fn field ->
      if field["name"] == name, do: {field["type"], field["values"]}
    end)
  end

  defp view_value({"boolean", _values}, value) when is_boolean(value), do: value

  defp view_value({"boolean", _values}, value) when value in ["true", "false"],
    do: value == "true"

  defp view_value({"choice", values}, value) when is_binary(value) or is_atom(value) do
    value = to_string(value)
    if values in [nil, []] or value in values, do: value
  end

  defp view_value(_type, _value), do: nil

  @doc "Whether people sign in to the application `plan` builds."
  def accounts?(%__MODULE__{} = plan) do
    organizations?(plan) or "accounts" in plan.items or subscriptions?(plan) or
      members_pages(plan) != [] or
      Enum.any?(plan.entities, &(scope(&1) == "account" or &1["follows"] == "account"))
  end

  @doc """
  The paths of the pages `plan` marks `"access": "members"`, in plan order:
  a signed-out visitor at one is sent to sign in.
  """
  def members_pages(%__MODULE__{} = plan),
    do: for(%{"path" => path, "access" => "members"} <- plan.pages, do: path)

  @doc """
  The plan with every visitor entity following the account when people
  sign in, so what a visitor wrote is theirs after signing in.
  """
  def with_owners(%__MODULE__{} = plan) do
    if accounts?(plan) do
      %{plan | entities: Enum.map(plan.entities, &owned/1)}
    else
      plan
    end
  end

  defp owned(entity) do
    if scope(entity) == "visitor" and is_nil(entity["follows"]),
      do: Map.merge(entity, %{"scope" => "visitor", "follows" => "account"}),
      else: entity
  end

  @doc "Whether people belong to organizations in the application `plan` builds."
  def organizations?(%__MODULE__{} = plan) do
    "organizations" in plan.items or Enum.any?(plan.entities, &(scope(&1) == "organization"))
  end

  @doc """
  Every role and the operation slugs it may run: the plan's own, over
  `owner` and `admin` allowed every operation and `member` every one but a
  delete.
  """
  def roles(%__MODULE__{} = plan) do
    all = Enum.map(plan.operations, & &1["slug"])
    member = for %{"kind" => kind, "slug" => slug} <- plan.operations, kind != "delete", do: slug

    %{"owner" => "*", "admin" => "*", "member" => member}
    |> Map.merge(plan.roles)
    |> Map.new(fn
      {role, "*"} -> {role, all}
      {role, slugs} -> {role, Enum.filter(List.wrap(slugs), &(&1 in all))}
    end)
  end

  @doc "Whether the application `plan` builds sells subscriptions."
  def subscriptions?(%__MODULE__{} = plan), do: plan.plans != [] or "subscriptions" in plan.items

  @doc """
  The plan with the items its scopes and plans need: what it sells is
  subscribed to by an organization or, without organizations, an account.
  """
  def with_items(%__MODULE__{} = plan) do
    needed =
      cond do
        organizations?(plan) -> ["accounts", "organizations"]
        accounts?(plan) -> ["accounts"]
        true -> []
      end

    sold = if subscriptions?(plan), do: ["subscriptions"], else: []
    %{plan | items: Enum.uniq(plan.items ++ needed ++ sold)}
  end

  defp upsert(entries, [], _key), do: entries

  defp upsert(entries, [entry | rest], key) do
    index = Enum.find_index(entries, &(&1[key] == entry[key]))

    entries
    |> then(fn entries ->
      if index,
        do: List.update_at(entries, index, &restated(&1, entry)),
        else: entries ++ [entry]
    end)
    |> upsert(rest, key)
  end

  defp restated(%{"fields" => [_ | _] = before}, %{"fields" => [_ | _] = fields} = entry) do
    by_name = Map.new(before, &{&1["name"], &1})
    %{entry | "fields" => Enum.map(fields, &Map.merge(Map.get(by_name, &1["name"], %{}), &1))}
  end

  defp restated(_before, entry), do: entry

  @doc "The entities each with its recorded or derived `table`."
  def with_tables(%__MODULE__{} = plan) do
    %{
      plan
      | entities:
          Enum.map(plan.entities, &Map.put_new(&1, "table", LagrangeApp.Naming.table(&1["name"])))
    }
  end

  @doc """
  Records `items` the catalog does not hold as skipped, each with the line of
  `encode/1` that names it.
  """
  def skip(%__MODULE__{} = plan, known) do
    unknown = Enum.reject(plan.items, &(&1 in known))
    lines = plan |> Map.put(:skipped, []) |> encode() |> String.split("\n")

    skipped =
      for item <- unknown do
        %{
          "item" => item,
          "line" => item_line(lines, item),
          "reason" => "the catalog has no item #{inspect(item)}, so nothing was installed for it"
        }
      end

    %{plan | skipped: skipped}
  end

  defp item_line(lines, item) do
    start = Enum.find_index(lines, &String.starts_with?(&1, ~s(  "items": ))) || 0

    lines
    |> Enum.drop(start)
    |> Enum.find_index(&(&1 |> String.trim() |> String.trim_trailing(",") == JSON.encode!(item)))
    |> case do
      nil -> start + 1
      offset -> start + offset + 1
    end
  end

  @doc "The tree a plan builds, as `path => contents`."
  def render(%__MODULE__{} = plan, opts) do
    LagrangeGen.Build.files(plan |> LagrangeGen.Traits.expand() |> with_tables(), opts)
  end

  defp stringify(map) when is_map(map),
    do: Map.new(map, fn {key, value} -> {to_string(key), stringify(value)} end)

  defp stringify(list) when is_list(list), do: Enum.map(list, &stringify/1)

  defp stringify(atom) when is_atom(atom) and atom not in [nil, true, false],
    do: Atom.to_string(atom)

  defp stringify(other), do: other

  defp pretty(map, _depth) when is_map(map) and map_size(map) == 0, do: "{}"

  defp pretty(map, depth) when is_map(map) do
    pad = String.duplicate("  ", depth + 1)

    entries =
      map
      |> Enum.sort_by(fn {key, _value} -> rank(key) end)
      |> Enum.map(fn {key, value} -> [pad, JSON.encode!(key), ": ", pretty(value, depth + 1)] end)
      |> Enum.intersperse(",\n")

    ["{\n", entries, "\n", String.duplicate("  ", depth), "}"]
  end

  defp pretty([], _depth), do: "[]"

  defp pretty(list, depth) when is_list(list) do
    pad = String.duplicate("  ", depth + 1)

    entries =
      list
      |> Enum.map(&[pad, pretty(&1, depth + 1)])
      |> Enum.intersperse(",\n")

    ["[\n", entries, "\n", String.duplicate("  ", depth), "]"]
  end

  defp pretty(scalar, _depth), do: JSON.encode!(scalar)

  defp rank(key) do
    cond do
      index = Enum.find_index(@order, &(&1 == key)) -> {0, index, key}
      index = Enum.find_index(@first, &(&1 == key)) -> {1, index, key}
      true -> {2, 0, key}
    end
  end
end
