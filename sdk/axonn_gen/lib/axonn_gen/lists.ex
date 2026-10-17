defmodule AxonnGen.Lists do
  @moduledoc """
  Searched, sorted and paged lists (`design/FR-371`): the `PageData` reads
  that apply `?q=`, `?sort=` and `?page=` in the query and compose with a
  view, the `<Web>.Lists` controls that keep them in the address, and the
  generated test of an entity's search and pages.
  """

  alias AxonnGen.Plan

  @doc "Where the controls module goes."
  def path(app), do: "lib/#{app}_web/lists.ex"

  @doc "Where `table`'s list test goes."
  def test_path(app, table), do: "test/#{app}_web/lists/#{table}_test.exs"

  @doc "The `@lists` attribute of `PageData` for `lists`, table to `Plan.list/1`."
  def attribute(lists) do
    shapes =
      Map.new(lists, fn {table, list} ->
        {table,
         %{
           key: String.to_atom(table),
           search: Enum.map(list.search, &String.to_atom/1),
           sort: Enum.map(list.sort, &String.to_atom/1),
           per_page: list.per_page
         }}
      end)

    "\n  @lists #{inspect(shapes, limit: :infinity)}\n"
  end

  @doc "`PageData`'s read helpers when some list is searched, sorted or paged."
  def helpers(views?, lists) do
    searched = for {table, %{search: [_ | _] = fields}} <- Enum.sort(lists), do: {table, fields}

    """

      defp records(read, filter, list) do
        {query, size} = query(filter, list)

        case read.(query: query) do
          {:ok, records} -> paged(records, size)
          {:error, error} -> unread(error)
        end
      rescue
        error -> unread(error)
      end

      defp query(filter, list) do
        {table, params} = list || {nil, %{}}
        shape = Map.get(@lists, table, %{search: [], sort: [], per_page: nil})
        params = if is_map(params), do: params, else: %{}

        query =
          [sort: sorted(shape.sort, params["sort"]) ++ [inserted_at: :asc]]
          |> where(filter)
          |> where(search(table, shape.search, params["q"]))

        case shape.per_page do
          nil -> {query, nil}
          size -> {query ++ [limit: size + 1, offset: (page(params) - 1) * size], size}
        end
      end

      defp where(query, filter) when filter in [nil, []], do: query
      defp where(query, filter), do: [{:filter, filter} | query]

      defp sorted(fields, "-" <> field), do: for(by <- fields, Atom.to_string(by) == field, do: {by, :desc})
      defp sorted(fields, field) when is_binary(field), do: for(by <- fields, Atom.to_string(by) == field, do: {by, :asc})
      defp sorted(_fields, _none), do: []
    #{search(searched)}
      defp page(%{"page" => page}) when is_binary(page) do
        case Integer.parse(page) do
          {page, ""} when page > 1 -> page
          _first -> 1
        end
      end

      defp page(_params), do: 1

      defp paged(records, nil), do: records
      defp paged(records, size), do: {Enum.take(records, size), length(records) > size}

      defp listing(assigns, params) do
        params = if is_map(params), do: params, else: %{}

        Enum.reduce(@lists, Map.put(assigns, :list, %{}), fn {table, shape}, assigns ->
          {records, more?} =
            case Map.fetch!(assigns, shape.key) do
              {records, more?} -> {records, more?}
              records -> {records, false}
            end

          assigns
          |> Map.put(shape.key, records)
          |> put_in([:list, table], %{
            q: text(params["q"]),
            sort: text(params["sort"]),
            page: page(params),
            more: more?,
            view: Map.get(assigns, :view),
            search: shape.search != [],
            sort_by: Enum.map(shape.sort, &Atom.to_string/1),
            per_page: shape.per_page
          })
        end)
      end

      defp text(value) when is_binary(value), do: value
      defp text(_value), do: ""
    #{if views?, do: "\n  defp filter(table, view), do: get_in(@views, [table, view]) || []\n", else: ""}
      defp unread(error) do
        require Logger
        Logger.warning("page rows could not be read: " <> Exception.format_banner(:error, error))
        []
      end
    """
  end

  defp search([]) do
    """

      defp search(_table, _fields, _q), do: nil
    """
  end

  defp search(searched) do
    clauses =
      Enum.map_join(searched, "\n", fn {table, fields} ->
        matches =
          Enum.map_join(fields, " or ", &"contains(string_downcase(#{&1}), ^q)")

        "  defp searched(#{inspect(table)}, q), do: Ash.Expr.expr(#{matches})\n"
      end)

    """

      defp search(_table, [], _q), do: nil

      defp search(table, _fields, q) when is_binary(q) do
        case q |> String.trim() |> String.downcase() do
          "" -> nil
          q -> searched(table, q)
        end
      end

      defp search(_table, _fields, _q), do: nil

      require Ash.Expr

    #{clauses}
    """
  end

  @doc "The `<Web>.Lists` controls: a search and sort form and the page links, both plain GETs of the address."
  def source(web) do
    ~S'''
    defmodule __WEB__.Lists do
      @moduledoc "The search, sort and page controls over a list, kept in the page address (design/FR-371)."
      use Phoenix.Component

      attr :table, :string, required: true
      attr :list, :map, default: nil

      def controls(assigns) do
        ~H"""
        <form :if={@list && (@list.search or @list.sort_by != [])} method="get" data-generated="list" data-list={@table}>
          <input :if={@list.view} type="hidden" name="view" value={@list.view} />
          <input :if={@list.search} type="search" name="q" value={@list.q} aria-label="Search" placeholder="Search" />
          <select :if={@list.sort_by != []} name="sort" aria-label="Sort">
            <option value="" selected={@list.sort == ""}>Oldest first</option>
            <option :for={{value, label} <- orders(@list.sort_by)} value={value} selected={@list.sort == value}>{label}</option>
          </select>
          <button type="submit">{if @list.search, do: "Search", else: "Sort"}</button>
        </form>
        <nav :if={@list && @list.per_page && (@list.page > 1 or @list.more)} data-generated="pages" data-list={@table} aria-label="Pages">
          <a :if={@list.page > 1} rel="prev" href={address(@list, @list.page - 1)}>Previous</a>
          <span aria-current="page">Page {@list.page}</span>
          <a :if={@list.more} rel="next" href={address(@list, @list.page + 1)}>Next</a>
        </nav>
        """
      end

      defp orders(fields) do
        for field <- fields, {value, order} <- [{field, "A to Z"}, {"-" <> field, "Z to A"}] do
          {value, Phoenix.Naming.humanize(field) <> ", " <> order}
        end
      end

      defp address(list, page) do
        query =
          Enum.reject([view: list.view, q: list.q, sort: list.sort, page: page], fn {_key, value} ->
            value in [nil, "", 1]
          end)

        "?" <> URI.encode_query(query)
      end
    end
    '''
    |> String.replace("__WEB__", inspect(web))
    |> Code.format_string!()
    |> IO.iodata_to_binary()
    |> Kernel.<>("\n")
  end

  @doc "The HEEx expression that renders `table`'s controls on a page of `web`."
  def controls(web, table),
    do: ~s|#{inspect(web)}.Lists.controls(%{table: "#{table}", list: @list["#{table}"]})|

  @doc "The kit's files for `plan`'s lists: the controls module and each list's test."
  def files(app, names, plan) do
    case for(entity <- plan.entities, Plan.list(entity), do: entity) do
      [] ->
        %{}

      listed ->
        for entity <- listed,
            source = test_source(names, app, entity),
            into: %{path(app) => source(names.web)} do
          {test_path(app, entity["table"] || AxonnApp.Naming.table(entity["name"])), source}
        end
    end
  end

  @doc """
  The test of `entity`'s search (S1) and pages (S2), or `nil` for an entity
  it cannot seed and read as a visitor: it finds the page listing the rows
  it seeded, then reads that page's address with `?q=` and `?page=`.
  """
  def test_source(names, app, entity) do
    list = Plan.list(entity)

    with true <- Plan.scope(entity) in ~w(visitor public),
         [] <- for(%{"kind" => "belongs_to"} = link <- entity["relations"] || [], do: link),
         %{"name" => marker} <-
           Enum.find(entity["fields"] || [], &(&1["type"] in ["string", "text"])),
         true <- marker in list.search or list.per_page != nil do
      render(names, app, entity, list, marker)
    else
      _untestable -> nil
    end
  end

  defp render(names, app, entity, list, marker) do
    table = entity["table"] || AxonnApp.Naming.table(entity["name"])
    sort = if marker in list.sort, do: ~s|"&sort=#{marker}"|, else: ~s|""|

    search_test =
      if marker in list.search,
        do: ~S'''

          test "a search finds rows by part of their text, and the address keeps it", %{mark: mark} do
            for name <- ["Anna", "Joanne", "Bob"], do: seed!(%{__MARKER__: name <> "-" <> mark})
            {path, _html} = listing("Bob-" <> mark, "")

            html = listed(path <> "?q=ANN")

            assert html =~ "Anna-" <> mark
            assert html =~ "Joanne-" <> mark
            refute html =~ "Bob-" <> mark

            if html =~ ~s(data-generated="list"), do: assert(html =~ ~s(value="ANN"))
          end
        ''',
        else: ""

    pages_test =
      if list.per_page,
        do: ~S'''

          test "each page shows the next __PER__ rows", %{mark: mark} do
            total = __PER__ * 2 + 5
            for n <- 1..total, do: seed!(%{__MARKER__: row(mark, n)})
            {path, html} = listing(row(mark, 1), "?page=1" <> __SORT__)

            refute html =~ row(mark, __PER__ + 1)

            second = listed(path <> "?page=2" <> __SORT__)
            assert second =~ row(mark, __PER__ + 1)
            assert second =~ row(mark, __PER__ * 2)
            refute second =~ row(mark, __PER__)
            refute second =~ row(mark, __PER__ * 2 + 1)

            third = listed(path <> "?page=3" <> __SORT__)
            assert third =~ row(mark, __PER__ * 2 + 1)
            assert third =~ row(mark, total)
            refute third =~ row(mark, __PER__ * 2)
          end

          defp row(mark, n), do: "row-" <> mark <> "-" <> String.pad_leading(Integer.to_string(n), 4, "0") <> "."
        ''',
        else: ""

    ~S'''
    defmodule __WEB__.Lists.__CAMEL__Test do
      use ExUnit.Case, async: false

      import Phoenix.ConnTest

      @endpoint __WEB__.Endpoint
      @resource __RESOURCE__

      setup do
        owner = Ecto.Adapters.SQL.Sandbox.start_owner!(__REPO__, shared: true)
        on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(owner) end)

        mark = Integer.to_string(System.unique_integer([:positive]))
        Process.put(:visitor, "list-test-visitor-" <> mark)
        %{mark: mark}
      end
    __SEARCH____PAGES__
      defp seed!(attrs) do
        owner =
          if Ash.Resource.Info.attribute(@resource, :visitor_id),
            do: %{visitor_id: Process.get(:visitor)},
            else: %{}

        __WEB__.Samples.seed!(@resource, Map.merge(owner, attrs))
      end

      defp listing(text, query) do
        pages =
          for %{verb: :get, path: path} <- Phoenix.Router.routes(__WEB__.Router),
              not String.contains?(path, [":", "*"]),
              do: path

        Enum.find_value(pages, fn path ->
          html = listed(path <> query)
          if html =~ text, do: {path, html}
        end) || flunk("no page of #{inspect(pages)} lists the __TABLE__ rows")
      end

      defp listed(path) do
        build_conn()
        |> Plug.Test.init_test_session(%{visitor_id: Process.get(:visitor)})
        |> get(path)
        |> then(&if(&1.status == 200, do: &1.resp_body, else: ""))
      end
    end
    '''
    |> String.replace("__SEARCH__", search_test)
    |> String.replace("__PAGES__", pages_test)
    |> String.replace("__WEB__", inspect(names.web))
    |> String.replace("__CAMEL__", Macro.camelize(table))
    |> String.replace("__RESOURCE__", AxonnApp.Naming.module(app, entity["name"]))
    |> String.replace("__REPO__", inspect(names.repo))
    |> String.replace("__MARKER__", marker)
    |> String.replace("__TABLE__", table)
    |> String.replace("__PER__", to_string(list.per_page))
    |> String.replace("__SORT__", sort)
    |> Code.format_string!()
    |> IO.iodata_to_binary()
    |> Kernel.<>("\n")
  end
end
