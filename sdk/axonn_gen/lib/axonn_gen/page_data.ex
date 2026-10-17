defmodule AxonnGen.PageData do
  @moduledoc """
  `<App>Web.PageData`: the assigns every page renders from. An operation on
  an entity needs that entity's rows, read for the visitor, among them. In
  an application people sign in to, each entity's rows are read as its scope
  says: the account's as the actor, the organization's as its tenant
  (`design/FR-336`, `design/FR-337`).
  """

  alias AxonnGen.Plan

  @doc "The module for an application people sign in to, reading each entity for the `Who` given."
  def source(web, domain, entities, operations, :accounts) do
    written = MapSet.new(operations, & &1["entity"])
    domain = inspect(domain)
    views = views(entities)
    lists = lists(entities)

    {reads, needs} =
      Enum.map_reduce(entities, MapSet.new(), fn entity, needs ->
        table = entity["table"] || AxonnApp.Naming.table(entity["name"])
        {read, need} = scoped_read(domain, table, entity, MapSet.member?(written, entity["name"]))

        {",\n      #{table}: " <> listed(filtered(read, table, views), table, views, lists),
         MapSet.union(needs, MapSet.new(need))}
      end)

    reads = Enum.join(reads)

    """
    defmodule #{inspect(web)}.PageData do
      @moduledoc "The assigns every page renders from: its records, read for the person or visitor, and no refusal."
    #{views_attribute(views)}#{lists_attribute(lists)}
      def load(page, #{if reads =~ "who", do: "who", else: "_who"}#{view_param(views, lists)}) do
        %{
          page: page,
          errors: %{},
          values: %{}#{view_assign(views)}#{reads}
        }#{listing_call(lists, views)}
      end
    #{reload(views, lists, "who")}#{if entities == [], do: "", else: scoped_helpers(needs, views, lists) <> records(views, lists)}end
    """
  end

  @doc false
  def scoped_read(domain, table, entity, written?) do
    case {Plan.scope(entity), entity["follows"], written?} do
      {"organization", _follows, _written} ->
        {"as(member(who), fn opts -> #{domain}.list_#{table}(opts) end)", [:as, :member]}

      {"account", _follows, _written} ->
        {"as(person(who), fn opts -> #{domain}.list_#{table}(opts) end)", [:as, :person]}

      {_visitor, "account", true} ->
        {"records(fn query -> #{domain}.list_#{table}_for_person(who.visitor_id, user_id(who), query) end)",
         [:user_id]}

      {_visitor, _follows, true} ->
        {"records(fn query -> #{domain}.list_#{table}_for_visitor(who.visitor_id, query) end)",
         []}

      {_visitor, _follows, false} ->
        {"records(fn query -> #{domain}.list_#{table}(query) end)", []}
    end
  end

  @helpers [
    as: """

      defp as(nil, _read), do: []
      defp as(scope, read), do: records(&read.(&1 ++ scope))
    """,
    person: """

      defp person(%{user: %{} = user}), do: [actor: user]
      defp person(_who), do: nil
    """,
    member: """

      defp member(%{user: %{} = user, organization_id: organization}) when is_binary(organization),
        do: [actor: user, tenant: organization]

      defp member(_who), do: nil
    """,
    user_id: """

      defp user_id(%{user: %{id: id}}), do: id
      defp user_id(_who), do: nil
    """
  ]

  @doc false
  def helper(need), do: Keyword.fetch!(@helpers, need)

  defp scoped_helpers(needs, _views, lists) when lists != %{} do
    for {need, source} <- @helpers, MapSet.member?(needs, need), into: "" do
      if need != :as,
        do: source,
        else: """

          defp as(nil, _read, _filter, _list), do: []
          defp as(scope, read, filter, list), do: records(&read.(&1 ++ scope), filter, list)
        """
    end
  end

  defp scoped_helpers(needs, views, _lists) do
    for {need, source} <- @helpers, MapSet.member?(needs, need), into: "" do
      if views == %{} or need != :as,
        do: source,
        else: """

          defp as(nil, _read, _filter), do: []
          defp as(scope, read, filter), do: records(&read.(&1 ++ scope), filter)
        """
    end
  end

  @doc "The whole module, reading every entity's rows for the visitor its operations write for."
  def source(web, domain, entities, operations) do
    written = MapSet.new(operations, & &1["entity"])
    views = views(entities)
    lists = lists(entities)

    reads =
      Enum.map_join(entities, "", fn entity ->
        table = entity["table"] || AxonnApp.Naming.table(entity["name"])

        call =
          if MapSet.member?(written, entity["name"]),
            do: "#{inspect(domain)}.list_#{table}_for_visitor(visitor_id, query)",
            else: "#{inspect(domain)}.list_#{table}(query)"

        ",\n      #{table}: " <>
          listed(filtered("records(fn query -> #{call} end)", table, views), table, views, lists)
      end)

    visitor = if reads =~ "visitor_id,", do: "visitor_id", else: "_visitor_id"

    """
    defmodule #{inspect(web)}.PageData do
      @moduledoc "The assigns every page renders from: its records, read for the visitor, and no refusal."
    #{views_attribute(views)}#{lists_attribute(lists)}
      def load(page, #{visitor}#{view_param(views, lists)}) do
        %{
          page: page,
          errors: %{},
          values: %{}#{view_assign(views)}#{reads}
        }#{listing_call(lists, views)}
      end
    #{reload(views, lists, "visitor_id")}#{if entities == [], do: "", else: records(views, lists)}end
    """
  end

  defp records(views, lists) when lists == %{}, do: records(views)
  defp records(views, lists), do: AxonnGen.Lists.helpers(views != %{}, lists)

  defp records(views) when views == %{} do
    """

      defp records(read) do
        case read.(query: [sort: [inserted_at: :asc]]) do
          {:ok, records} -> records
          {:error, error} -> unread(error)
        end
      rescue
        error -> unread(error)
      end

      defp unread(error) do
        require Logger
        Logger.warning("page rows could not be read: " <> Exception.format_banner(:error, error))
        []
      end
    """
  end

  defp records(_views) do
    """

      defp records(read, []), do: records(read, nil)

      defp records(read, filter) do
        query = if filter, do: [filter: filter, sort: [inserted_at: :asc]], else: [sort: [inserted_at: :asc]]

        case read.(query: query) do
          {:ok, records} -> records
          {:error, error} -> unread(error)
        end
      rescue
        error -> unread(error)
      end

      defp filter(table, view), do: get_in(@views, [table, view]) || []

      defp unread(error) do
        require Logger
        Logger.warning("page rows could not be read: " <> Exception.format_banner(:error, error))
        []
      end
    """
  end

  defp views(entities) do
    for entity <- entities,
        views = Plan.views(entity),
        views != [],
        into: %{} do
      {entity["table"] || AxonnApp.Naming.table(entity["name"]),
       Map.new(views, &{&1["slug"], view_filter(entity, &1)})}
    end
  end

  defp view_filter(_entity, %{"field" => field, "value" => value}) when is_boolean(value),
    do: [{String.to_atom(field), value}]

  defp view_filter(entity, %{"field" => field, "value" => value}) do
    listed? =
      Enum.any?(entity["fields"] || [], &(&1["name"] == field and &1["values"] not in [nil, []]))

    [{String.to_atom(field), if(listed?, do: String.to_atom(value), else: value)}]
  end

  defp view_filter(_entity, _all), do: []

  defp filtered(read, _table, views) when views == %{}, do: read

  defp filtered(read, table, _views),
    do: String.replace_suffix(read, ")", ~s|, filter("#{table}", view))|)

  defp lists(entities) do
    for entity <- entities, list = Plan.list(entity), into: %{} do
      {entity["table"] || AxonnApp.Naming.table(entity["name"]), list}
    end
  end

  defp listed(read, _table, _views, lists) when lists == %{}, do: read

  defp listed(read, table, views, lists) do
    filter = if views == %{}, do: "nil", else: ~s|filter("#{table}", view)|
    list = if Map.has_key?(lists, table), do: ~s|{"#{table}", params}|, else: "nil"

    read
    |> String.replace_suffix(~s|, filter("#{table}", view))|, ")")
    |> String.replace_suffix(")", ", #{filter}, #{list})")
  end

  defp lists_attribute(lists) when lists == %{}, do: ""
  defp lists_attribute(lists), do: AxonnGen.Lists.attribute(lists)

  defp listing_call(lists, _views) when lists == %{}, do: ""

  defp listing_call(_lists, _views), do: "\n    |> listing(params)"

  defp views_attribute(views) when views == %{}, do: ""
  defp views_attribute(views), do: "\n  @views #{inspect(views)}\n"

  defp view_param(views, lists) when lists == %{}, do: view_param(views)

  defp view_param(views, _lists),
    do: ", #{if views == %{}, do: "_view", else: "view"} \\\\ nil, params \\\\ %{}"

  defp view_param(views) when views == %{}, do: ""
  defp view_param(_views), do: ", view \\\\ nil"

  defp view_assign(views) when views == %{}, do: ""

  defp view_assign(_views),
    do:
      ",\n      view: if(Enum.any?(@views, fn {_table, views} -> Map.has_key?(views, view) end), do: view)"

  defp reload(views, lists, who) when lists == %{}, do: reload(views, who)

  defp reload(_views, _lists, who) do
    """

      @doc "The page's assigns again, for `view` and the list address in `params`."
      def reload(assigns, view, params \\\\ %{}), do: load(assigns.page, assigns.#{who}, view, params)
    """
  end

  defp reload(views, _who) when views == %{}, do: ""

  defp reload(_views, who) do
    """

      @doc "The page's assigns again, for `view`."
      def reload(assigns, view), do: load(assigns.page, assigns.#{who}, view)
    """
  end

  def ensure_records(igniter, %{kind: :create}), do: igniter

  def ensure_records(igniter, %{table: table}) do
    path = AxonnGen.web_dir(igniter) <> "/page_data.ex"
    read = "#{inspect(AxonnGen.domain(igniter))}.list_#{table}_for_visitor(visitor_id, query)"

    igniter
    |> AxonnGen.insert(
      path,
      "def load(page, visitor_id)",
      "def load(page, _visitor_id)",
      "def load(page, visitor_id)"
    )
    |> AxonnGen.insert(
      path,
      ~r/\b#{table}: records\(/,
      "values: %{}",
      "values: %{},\n      #{table}: records(fn query -> #{read} end)"
    )
    |> AxonnGen.insert(path, "defp records(", ~r/end\s*\z/, records(%{}) <> "end\n")
  end
end
