defmodule AxonnGen.RecordPages do
  @moduledoc """
  A page per record at `/<table>/:id` for each plan entity marked
  `record_page` (`design/FR-370`): the record read as its list is read, its
  fields, its update and delete forms, and the rows of every `has_many`
  relation, each linking to its own page. A record the reader may not read
  is not found.
  """

  alias AxonnApp.Naming
  alias AxonnGen.PageData
  alias AxonnGen.Plan
  alias AxonnGen.Traits

  @doc "The plan's entities that have a record page."
  def entities(plan), do: Enum.filter(plan.entities, &(&1["record_page"] == true))

  @doc "The entities with record pages whose rows also show as a board of their stages (`design/FR-372`)."
  def boards(plan), do: Enum.filter(entities(plan), &Traits.stages/1)

  @doc "Each record-page entity's other views of its rows, as `{entity, view}`: its board, its rows assigned to the reader."
  def views(plan),
    do: for(entity <- entities(plan), view <- Traits.views(entity), do: {entity, view})

  @doc "Where `entity`'s record pages live, `/<table>`, or nil when it has none."
  def path(%{"record_page" => true} = entity),
    do: "/" <> (entity["table"] || Naming.table(entity["name"]))

  def path(_entity), do: nil

  @doc "Whether `operation`'s page is a record page (`/<table>/:id`), the only page its form sits on."
  def on_record?(%{page: page}) when is_binary(page), do: String.contains?(page, "/:")
  def on_record?(%{"page" => page}) when is_binary(page), do: String.contains?(page, "/:")
  def on_record?(_operation), do: false

  @doc "The files the record pages of `plan` need, given its built `operations`."
  def files(app, names, plan, operations) do
    case entities(plan) do
      [] ->
        %{}

      pages ->
        accounts? = Plan.accounts?(plan)
        dir = "lib/#{app}_web"
        web = inspect(names.web)

        %{
          "#{dir}/records.ex" => records(web, inspect(names.domain), plan, pages, accounts?),
          "#{dir}/controllers/record_html.ex" => html(web, plan, pages, operations)
        }
        |> Map.merge(served(plan.render, dir, web, plan, pages, operations, accounts?))
        |> Map.merge(downloads(dir, web, inspect(names.domain), pages, accounts?))
        |> Map.new(fn {path, source} -> {path, formatted(source)} end)
        |> Map.merge(tests(app, names, plan, pages))
        |> Map.merge(board_tests(app, names, plan))
        |> Map.merge(notes_tests(app, names, pages))
        |> Map.merge(assignee_tests(app, names, pages))
        |> Map.merge(files_tests(app, names, pages, operations))
    end
  end

  defp formatted(source),
    do: source |> Code.format_string!() |> IO.iodata_to_binary() |> Kernel.<>("\n")

  @doc "`router` with a route for each record page it lacks, in the browser scope."
  def routed(router, plan) do
    case Enum.reject(routes(plan), &String.contains?(router, &1)) do
      [] ->
        router

      missing ->
        String.replace(
          router,
          "    pipe_through :browser\n",
          "    pipe_through :browser\n\n" <> Enum.map_join(missing, &("    " <> &1 <> "\n")),
          global: false
        )
    end
  end

  @doc """
  `layout` with a link to each view of the plan's rows, a board or the rows
  assigned to the reader, above its content, so a view is reached before any
  row is: one `nav[data-generated=views]`, replaced on each build.
  """
  def linked(layout, plan) do
    layout = Regex.replace(~r/<nav data-generated="views".*?<\/nav>\n/s, layout, "")

    case views(plan) do
      [] ->
        layout

      views ->
        links =
          Enum.map_join(views, fn {entity, view} ->
            rows = path(entity) |> String.trim_leading("/") |> String.replace("_", " ")
            text = if view == "board", do: "board", else: "assigned to me"

            ~s(  <a href="#{path(entity)}/#{view}">#{String.capitalize(rows)} #{text}</a>\n)
          end)

        String.replace(
          layout,
          "{@inner_content}",
          ~s(<nav data-generated="views" style="display:flex;flex-wrap:wrap;gap:1rem;padding:.5rem 1rem;font-size:.875rem">\n) <>
            links <> "</nav>\n{@inner_content}",
          global: false
        )
    end
  end

  defp routes(plan) do
    views =
      for {entity, view} <- views(plan) do
        if plan.render == "live",
          do: ~s(live "#{path(entity)}/#{view}", #{view_live(entity, view)}),
          else: ~s(get "#{path(entity)}/#{view}", RecordController, :#{name(entity)}_#{view})
      end

    views ++ record_routes(plan)
  end

  defp record_routes(plan) do
    downloads =
      for entity <- entities(plan),
          Traits.files(entity),
          do: ~s(get "#{path(entity)}/:id/files/:field", FileController, :#{name(entity)})

    pages =
      for entity <- entities(plan) do
        if plan.render == "live",
          do: ~s(live "#{path(entity)}/:id", #{live(entity)}),
          else: ~s(get "#{path(entity)}/:id", RecordController, :#{name(entity)})
      end

    downloads ++ pages
  end

  defp name(entity), do: Macro.underscore(entity["name"])
  defp live(entity), do: entity["name"] <> "RecordLive"
  defp view_live(entity, view), do: entity["name"] <> Macro.camelize(view) <> "Live"
  defp table(entity), do: entity["table"] || Naming.table(entity["name"])

  # --- reading ----------------------------------------------------------------

  defp records(web, domain, plan, pages, accounts?) do
    written = MapSet.new(plan.operations, & &1["entity"])
    who = if accounts?, do: "who", else: "visitor_id"
    read = &read(domain, &1, MapSet.member?(written, &1["name"]), accounts?)

    {loads, needs} =
      Enum.map_reduce(pages, MapSet.new(), fn entity, needs ->
        {call, need} = read.(entity)

        {related, related_needs} =
          Enum.map_reduce(related(plan, entity), MapSet.new(), fn {relation, child, key}, acc ->
            {child_call, child_need} = read.(child)

            {",\n        #{relation}: " <> filtered(child_call, "#{key}: id"),
             MapSet.union(acc, MapSet.new(child_need))}
          end)

        members = if Traits.assignee?(entity), do: ",\n        members: members(who)", else: ""

        source =
          load(entity, who, call, Enum.join(related) <> members <> attached(domain, entity))

        {source, needs |> MapSet.union(MapSet.new(need)) |> MapSet.union(related_needs)}
      end)

    {views, needs} =
      Enum.map_reduce(views(plan), needs, fn {entity, view}, needs ->
        {call, need} = read.(entity)
        needed = if view == "assigned", do: [:user_id | need], else: need
        {view_load(entity, view, who, call), MapSet.union(needs, MapSet.new(needed))}
      end)

    loads = loads ++ views

    members =
      if Enum.any?(pages, &Traits.assignee?/1),
        do: members(String.replace_suffix(web, "Web", "")),
        else: ""

    helpers =
      for need <- [:person, :member, :user_id], need in needs, into: "", do: PageData.helper(need)

    """
    defmodule #{web}.Records do
      @moduledoc "Each record page's assigns: the record, read as its list is, and the rows that belong to it; nil when it is not the reader's to read."

      defmodule NotFound do
        defexception message: "not found", plug_status: 404
      end
    #{Enum.join(loads)}
      defp records(read, filter) do
        case read.(query: [filter: filter, sort: [inserted_at: :asc]]) do
          {:ok, records} -> records
          {:error, _error} -> []
        end
      rescue
        _error -> []
      end
    #{if :as in needs, do: as(), else: ""}#{helpers}#{members}end
    """
  end

  defp read(domain, entity, written?, true) do
    PageData.scoped_read(domain, table(entity), entity, written?)
  end

  defp read(domain, entity, written?, false) do
    call =
      if written?,
        do: "#{domain}.list_#{table(entity)}_for_visitor(visitor_id, query)",
        else: "#{domain}.list_#{table(entity)}(query)"

    {"records(fn query -> #{call} end)", []}
  end

  defp filtered(call, filter), do: String.replace_suffix(call, ")", ", #{filter})")

  defp load(entity, who, call, related) do
    used = if String.contains?(call <> related, who), do: who, else: "_" <> who

    """

      def #{name(entity)}(id, #{used}) do
        with {:ok, id} <- Ecto.UUID.cast(id),
             [record] <- #{filtered(call, "id: id")} do
          %{
            page: "#{path(entity)}/" <> id,
            errors: %{},
            values: %{},
            record: record#{related}
          }
        else
          _not_found -> nil
        end
      end
    """
  end

  defp attached(domain, entity) do
    case Traits.files(entity) do
      nil ->
        ""

      _files ->
        file = domain <> "." <> Macro.camelize(Naming.slug(Traits.file_entity(entity)))

        ",\n        files: AxonnApp.Traits.Attach.attached(#{file}, :#{Traits.file_link(entity)}, record.id, " <>
          "Map.get(record, :organization_id))"
    end
  end

  defp view_load(entity, "assigned", _who, call) do
    """

      def #{name(entity)}_assigned(who) do
        rows = if user_id(who), do: #{filtered(call, "assignee_id: user_id(who)")}, else: []
        %{page: "#{path(entity)}/assigned", errors: %{}, values: %{}, rows: rows}
      end
    """
  end

  defp view_load(entity, "board", who, call) do
    used = if String.contains?(call, who), do: who, else: "_" <> who

    """

      def #{name(entity)}_board(#{used}) do
        %{page: "#{path(entity)}/board", errors: %{}, values: %{}, rows: #{filtered(call, "[]")}}
      end
    """
  end

  defp members(app) do
    """

      defp members(%{organization_id: organization}) when is_binary(organization) do
        for membership <- #{app}.Accounts.Teams.members(organization),
            do: %{id: membership.user.id, email: to_string(membership.user.email)}
      end

      defp members(_who), do: []
    """
  end

  defp as do
    """

      defp as(nil, _read, _filter), do: []
      defp as(scope, read, filter), do: records(&read.(&1 ++ scope), filter)
    """
  end

  defp related(plan, entity) do
    for %{"kind" => "has_many", "name" => relation, "target" => target} <-
          entity["relations"] || [],
        child = Enum.find(plan.entities, &(&1["name"] == target)) do
      host = entity["name"]

      key =
        Enum.find_value(child["relations"] || [], Macro.underscore(entity["name"]) <> "_id", fn
          %{"kind" => "belongs_to", "name" => link, "target" => ^host} ->
            link <> "_id"

          _other ->
            nil
        end)

      {relation, child, key}
    end
  end

  # --- showing ----------------------------------------------------------------

  defp html(web, plan, pages, operations) do
    components =
      Enum.map_join(pages, "", &component(web, plan, &1, operations)) <>
        Enum.map_join(views(plan), "", fn
          {entity, "board"} -> board(plan, entity)
          {entity, "assigned"} -> assigned(entity)
        end)

    member =
      if Enum.any?(pages, &Traits.assignee?/1),
        do: """

          defp member(members, id), do: Enum.find_value(members, "", &(&1.id == id && &1.email))
        """,
        else: ""

    staged =
      if boards(plan) == [],
        do: "",
        else: """

          defp in_stage(rows, field, stage, first),
            do: Enum.filter(rows, &(to_string(Map.get(&1, field) || first) == stage))
        """

    """
    defmodule #{web}.RecordHTML do
      @moduledoc "The record pages: a record's fields, its forms and the rows that belong to it."
      use #{web}, :html
    #{components}
      defp shown(nil), do: ""
      defp shown(value), do: to_string(value)
    #{staged}#{member}end
    """
  end

  defp assigned(entity) do
    ~s'''

      def #{name(entity)}_assigned(assigns) do
        ~H"""
        <main data-generated="assigned">
          <h1>Assigned to me</h1>
          <ul>
            <li :for={row <- @rows}>
              <a href={"#{path(entity)}/" <> row.id}>{shown(row.#{label(entity)})}</a>
            </li>
          </ul>
        </main>
        """
      end
    '''
  end

  defp board(plan, entity) do
    %{field: field, values: values, closed: closed} = Traits.stages(entity)
    column = &column(plan, entity, field, values, &1)
    open = values -- closed

    shut =
      if closed == [],
        do: "",
        else:
          ~s(      <div data-generated="closed">\n#{Enum.map_join(closed, column)}      </div>\n)

    ~s'''

      def #{name(entity)}_board(assigns) do
        ~H"""
        <main data-generated="board">
          <h1>#{AxonnGen.humanize(table(entity))}</h1>
          <div data-generated="open">
    #{Enum.map_join(open, column)}      </div>
    #{shut}    </main>
        """
      end
    '''
  end

  defp column(plan, entity, field, values, stage) do
    index = Enum.find_index(values, &(&1 == stage))
    near = [{"Back to", Enum.at(values, index - 1)}, {"Move to", Enum.at(values, index + 1)}]

    moves =
      for {verb, to} <- near, to != nil, index > 0 or verb == "Move to", into: "" do
        move_form(plan, entity, field, to, "#{verb} #{AxonnGen.humanize(to)}")
      end

    """
            <section data-stage="#{stage}" id="stage-#{stage}">
              <h2>#{AxonnGen.humanize(stage)}</h2>
              <ul>
                <li :for={row <- in_stage(@rows, :#{field}, "#{stage}", "#{List.first(values)}")}>
                  <a href={"#{path(entity)}/" <> row.id}>{shown(row.#{label(entity)})}</a>
    #{moves}            </li>
              </ul>
            </section>
    """
  end

  defp move_form(plan, entity, field, to, text) do
    slug = Traits.move(entity)
    id = ~s(id={"#{slug}-#{to}-\#{row.id}"})

    {opened, hidden} =
      if plan.render == "live",
        do: {~s(<form #{id} phx-submit="#{slug}">), ""},
        else:
          {~s(<form #{id} method="post" action="#{Naming.operation_path(slug)}">),
           ~s|<input type="hidden" name="_csrf_token" value={Plug.CSRFProtection.get_csrf_token()} />| <>
             ~s(<input type="hidden" name="_page" value={@page} />)}

    "              #{opened}#{hidden}" <>
      ~s(<input type="hidden" name="id" value={row.id} />) <>
      ~s(<input type="hidden" name="#{field}" value="#{to}" />) <>
      ~s(<button type="submit">#{text}</button></form>\n)
  end

  defp component(web, plan, entity, operations) do
    fields =
      Enum.map_join(entity["fields"] || [], "", fn field ->
        "        <dt>#{AxonnGen.humanize(field["name"])}</dt>\n" <>
          "        <dd>#{shown_field(entity, field)}</dd>\n"
      end)

    forms =
      for operation <- operations,
          operation.entity == entity["name"],
          operation.kind in [:update, :delete],
          not linked?(operation),
          into: "" do
        page =
          if operation.kind == :delete,
            do: inspect(Naming.page_slug(operation.page)),
            else: "{@page}"

        members =
          for input <- operation.inputs,
              operation.fields[input]["type"] == "member",
              do: ~s("#{input}" => @members)

        links = if members == [], do: "", else: " links={%{#{Enum.join(members, ", ")}}}"

        "      <#{web}.Forms.#{AxonnGen.camelize(operation.slug)}.form values={@values} " <>
          "errors={@errors} page=#{page} records={[@record]}#{links}#{AxonnGen.Forms.uploads(operation)} />\n"
      end

    added =
      for {_relation, child, key} <- related(plan, entity),
          operation <- operations,
          operation.entity == child["name"],
          operation.kind == :create,
          key in operation.inputs,
          into: "" do
        "      " <> AxonnGen.Forms.call(web, operation, {:pinned, %{key => "@record.id"}}) <> "\n"
      end

    related =
      Enum.map_join(related(plan, entity), "", fn {relation, child, _key} ->
        cond do
          child["name"] == Traits.history(entity) -> history(relation)
          child["name"] == Traits.notes(entity) -> timeline(relation)
          true -> related_rows(relation, child)
        end
      end)

    board =
      Enum.map_join(Traits.views(entity), fn view ->
        text = if view == "board", do: "Board", else: "Assigned to me"
        ~s(      <a href="#{path(entity)}/#{view}" data-generated="#{view}">#{text}</a>\n)
      end)

    ~s'''

      def #{name(entity)}(assigns) do
        ~H"""
        <main data-generated="record">
          <h1>{shown(@record.#{label(entity)})}</h1>
    #{board}      <dl>
    #{fields}      </dl>
    #{forms}#{added}#{related}    </main>
        """
      end
    '''
  end

  defp history(relation) do
    """
          <section data-generated="history" id="#{relation}">
            <h2>History</h2>
            <ol>
              <li :for={row <- Enum.reverse(@#{relation})}>
                {shown(row.from_stage)} → {shown(row.to_stage)}, {shown(row.moved_at)}, {row.moved_by || "you"}
              </li>
            </ol>
          </section>
    """
  end

  defp timeline(relation) do
    """
          <section data-generated="notes" id="#{relation}">
            <h2>Notes</h2>
            <ol>
              <li :for={row <- Enum.reverse(@#{relation})}>
                <p>{shown(row.body)}</p>
                <small>{row.author || "you"}, {shown(row.inserted_at)}</small>
              </li>
            </ol>
          </section>
    """
  end

  defp related_rows(relation, child) do
    shown = "{row.#{label(child)}}"

    row =
      case path(child) do
        nil -> shown
        at -> ~s(<a href={"#{at}/" <> row.id}>#{shown}</a>)
      end

    """
          <section data-generated="related" id="#{relation}">
            <h2>#{AxonnGen.humanize(relation)}</h2>
            <ul>
              <li :for={row <- @#{relation}}>#{row}</li>
            </ul>
          </section>
    """
  end

  defp shown_field(entity, %{"type" => "file", "name" => name}) do
    file = ~s|@files["#{name}"]|
    href = ~s|"#{path(entity)}/" <> @record.id <> "/files/#{name}"|
    ~s(<a :if={#{file}} href={#{href}} data-generated="file" download>{#{file}.name}</a>)
  end

  defp shown_field(_entity, field), do: value("@record", field)

  defp value(var, %{"type" => "choice", "values" => [_ | _], "name" => name}),
    do: "{#{var}.#{name} && Phoenix.Naming.humanize(#{var}.#{name})}"

  defp value(var, %{"type" => "member", "name" => name}),
    do: "{member(@members, #{var}.#{name})}"

  defp value(var, %{"name" => name}), do: "{shown(#{var}.#{name})}"

  defp linked?(operation),
    do:
      Enum.any?(Map.get(operation, :links, %{}), fn {input, _link} ->
        input in operation.inputs
      end)

  @doc "The field a row of `entity` is shown by: its first text field, else its id."
  def label(entity) do
    Enum.find_value(entity["fields"] || [], "id", fn field ->
      if field["type"] in [nil, "string", "text"], do: field["name"]
    end)
  end

  # --- serving ----------------------------------------------------------------

  defp downloads(dir, web, domain, pages, accounts?) do
    who = if accounts?, do: "conn.assigns.who", else: "get_session(conn, :visitor_id)"

    actions =
      for entity <- pages, Traits.files(entity), into: "" do
        file = domain <> "." <> Macro.camelize(Naming.slug(Traits.file_entity(entity)))

        ~s|  def #{name(entity)}(conn, %{"id" => id, "field" => field}),\n| <>
          ~s|    do: sent(conn, Records.#{name(entity)}(id, #{who}), #{file}, :#{Traits.file_link(entity)}, field)\n\n|
      end

    if actions == "" do
      %{}
    else
      %{
        "#{dir}/controllers/file_controller.ex" => """
        defmodule #{web}.FileController do
          @moduledoc "A record's attached files, sent only to whoever may read the record (`design/FR-375`)."
          use #{web}, :controller

          alias #{web}.Records

        #{actions}  defp sent(conn, nil, _file, _link, _field), do: not_found(conn)

          defp sent(conn, %{record: record}, file, link, field) do
            case AxonnApp.Traits.Attach.fetch(file, link, record.id, field, Map.get(record, :organization_id)) do
              nil -> not_found(conn)
              found -> send_download(conn, {:binary, found.data}, filename: found.name, content_type: found.content_type)
            end
          end

          defp not_found(conn), do: conn |> put_status(:not_found) |> text("Not found")
        end
        """
      }
    end
  end

  defp served("live", dir, web, plan, pages, operations, accounts?) do
    Map.new(pages, fn entity ->
      {"#{dir}/live/#{name(entity)}_record_live.ex",
       live_view(web, entity, operations, accounts?, :record)}
    end)
    |> Map.merge(
      Map.new(views(plan), fn {entity, view} ->
        {"#{dir}/live/#{name(entity)}_#{view}_live.ex",
         live_view(web, entity, operations, accounts?, view)}
      end)
    )
  end

  defp served(_plain, dir, web, plan, pages, _operations, accounts?) do
    who = if accounts?, do: "conn.assigns.who", else: "get_session(conn, :visitor_id)"

    actions =
      Enum.map_join(pages, "", fn entity ->
        ~s|  def #{name(entity)}(conn, %{"id" => id}), do: show(conn, :#{name(entity)}, Records.#{name(entity)}(id, #{who}))\n|
      end) <>
        Enum.map_join(views(plan), "", fn {entity, view} ->
          ~s|  def #{name(entity)}_#{view}(conn, _params), do: show(conn, :#{name(entity)}_#{view}, Records.#{name(entity)}_#{view}(#{who}))\n|
        end)

    %{
      "#{dir}/controllers/record_controller.ex" => """
      defmodule #{web}.RecordController do
        use #{web}, :controller

        alias #{web}.Operations
        alias #{web}.Records

      #{actions}
        defp show(conn, _page, nil), do: conn |> put_status(:not_found) |> text("Not found")

        defp show(conn, page, assigns) do
          conn
          |> merge_assigns(Map.to_list(assigns))
          |> refill()
          |> render(page)
        end

        defp refill(conn) do
          with %{"operation" => name, "errors" => errors, "values" => values} <-
                 Phoenix.Flash.get(conn.assigns.flash, :form),
               {:ok, operation} <- Operations.operation(name) do
            merge_assigns(conn, errors: %{operation => errors}, values: %{operation => values})
          else
            _nothing_refused -> conn
          end
        end
      end
      """
    }
  end

  defp live_view(web, entity, operations, accounts?, shown) do
    after_delete =
      for %{kind: :delete, entity: name, slug: slug, page: page} <- operations,
          name == entity["name"],
          into: %{},
          do: {String.to_atom(slug), page}

    {who, assign, actor} =
      if accounts?,
        do: {"#{web}.Who.from_session(session)", "who: who", "socket.assigns.who"},
        else: {~s|session["visitor_id"]|, "visitor_id: who", "socket.assigns.visitor_id"}

    """
    defmodule #{web}.#{if shown == :record, do: live(entity), else: view_live(entity, shown)} do
      use #{web}, :live_view

      alias #{web}.Operations
      alias #{web}.Records
    #{left_for(after_delete)}
      @impl true
      def mount(#{if shown == :record, do: ~s(%{"id" => id}), else: "_params"}, session, socket) do
        who = #{who}

        case Records.#{name(entity)}#{if shown == :record, do: "(id, who)", else: "_#{shown}(who)"} do
          nil -> raise #{web}.Records.NotFound
          assigns -> {:ok, socket |> assign(#{assign}) |> assign(Map.to_list(assigns)) |> #{web}.Uploads.allow()}
        end
      end

      @impl true
      def render(assigns), do: #{web}.RecordHTML.#{name(entity)}#{if shown == :record, do: "", else: "_#{shown}"}(assigns)

      @impl true
      def handle_event(event, params, socket) do
        with {:ok, operation} <- Operations.operation(event) do
          {files, socket} = #{web}.Uploads.taken(socket)

          case Operations.submit(operation, Map.merge(params, files), #{actor}) do
            :ok ->
              {:noreply, push_navigate(socket, to: #{if after_delete == %{}, do: "socket.assigns.page", else: "Map.get(@left_for, operation, socket.assigns.page)"})}

            {:refused, messages} ->
              {:noreply,
               assign(socket,
                 errors: %{operation => messages},
                 values: %{operation => Operations.values(params)}
               )}
          end
        else
          :error -> {:noreply, socket}
        end
      end
    end
    """
  end

  defp left_for(empty) when empty == %{}, do: ""
  defp left_for(pages), do: "\n  @left_for #{inspect(pages)}\n"

  # --- testing ----------------------------------------------------------------

  defp tests(app, names, plan, pages) do
    for entity <- pages,
        source = test_source(app, names, plan, entity),
        into: %{},
        do: {"test/#{app}_web/records/#{table(entity)}_test.exs", source}
  end

  defp board_tests(app, names, plan) do
    for entity <- boards(plan),
        seedable?(entity),
        into: %{},
        do:
          {"test/#{app}_web/records/#{table(entity)}_board_test.exs",
           board_test(app, names, entity)}
  end

  defp notes_tests(app, names, pages) do
    for entity <- pages,
        Traits.notes(entity),
        seedable?(entity),
        into: %{},
        do:
          {"test/#{app}_web/records/#{table(entity)}_notes_test.exs",
           notes_test(app, names, entity)}
  end

  defp notes_test(app, names, entity) do
    web = inspect(names.web)
    module = Naming.module(app, entity["name"])
    slug = Traits.add_note(entity)
    link = Naming.slug(entity["name"]) <> "_id"
    page = ~s("#{path(entity)}/" <> record.id)

    """
    defmodule #{web}.Records.#{Macro.camelize(table(entity))}NotesTest do
      use ExUnit.Case, async: false

      import Phoenix.ConnTest

      @endpoint #{web}.Endpoint
      @visitor "notes-test-visitor"

      setup do
        owner = Ecto.Adapters.SQL.Sandbox.start_owner!(#{inspect(names.repo)}, shared: true)
        on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(owner) end)
        mark = Integer.to_string(System.unique_integer([:positive]))
        record = #{web}.Samples.seed!(#{module}, %{visitor_id: @visitor, #{label(entity)}: "notes-" <> mark})
        %{record: record, mark: mark}
      end

      test "a note added on a record's page shows first, with who wrote it and when", %{record: record, mark: mark} do
        assert :ok = #{web}.Operations.submit(:#{slug}, %{"body" => "older-" <> mark, "#{link}" => record.id}, @visitor)
        assert :ok = #{web}.Operations.submit(:#{slug}, %{"body" => "newer-" <> mark, "#{link}" => record.id}, @visitor)

        {200, html} = status(@visitor, #{page})
        [_before, notes] = String.split(html, ~s(data-generated="notes"))
        [newer, older] = String.split(notes, "newer-" <> mark)
        assert older =~ "older-" <> mark
        refute newer =~ "older-" <> mark
        assert older =~ "you, " <> Integer.to_string(Date.utc_today().year)
      end

      test "another visitor sees none of a record's notes", %{record: record, mark: mark} do
        assert :ok = #{web}.Operations.submit(:#{slug}, %{"body" => "private-" <> mark, "#{link}" => record.id}, @visitor)

        {status, body} = status("another-visitor", #{page})
        assert status == 404
        refute body =~ "private-" <> mark
      end

      defp status(visitor, path) do
        conn = build_conn() |> Plug.Test.init_test_session(%{visitor_id: visitor}) |> get(path)
        {conn.status, conn.resp_body}
      rescue
        error in Plug.Conn.WrapperError -> {Plug.Exception.status(error.reason), ""}
        error -> {Plug.Exception.status(error), ""}
      end
    end
    """
    |> Code.format_string!()
    |> IO.iodata_to_binary()
    |> Kernel.<>("\n")
  end

  defp files_tests(app, names, pages, operations) do
    for entity <- pages,
        %{fields: [field | _]} = files <- [Traits.files(entity)],
        seedable?(entity),
        operation =
          Enum.find(
            operations,
            &(&1.entity == entity["name"] and &1.kind == :update and field in &1.files)
          ),
        into: %{},
        do:
          {"test/#{app}_web/records/#{table(entity)}_files_test.exs",
           files_test(app, names, entity, operation, Map.put(files, :field, field))}
  end

  defp files_test(app, names, entity, operation, %{field: field, max_bytes: max, types: types}) do
    web = inspect(names.web)
    module = Naming.module(app, entity["name"])

    {filename, content_type} =
      case types do
        [type | _] ->
          if String.contains?(type, "/"),
            do: {"attached", type},
            else: {"attached." <> type, "application/octet-stream"}

        [] ->
          {"attached.txt", "text/plain"}
      end

    """
    defmodule #{web}.Records.#{Macro.camelize(table(entity))}FilesTest do
      use ExUnit.Case, async: false

      import Phoenix.ConnTest

      @endpoint #{web}.Endpoint
      @visitor "files-test-visitor"

      setup do
        owner = Ecto.Adapters.SQL.Sandbox.start_owner!(#{inspect(names.repo)}, shared: true)
        on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(owner) end)
        mark = Integer.to_string(System.unique_integer([:positive]))
        record = #{web}.Samples.seed!(#{module}, %{visitor_id: @visitor, #{label(entity)}: "files-" <> mark})
        %{record: record, mark: mark}
      end

      test "a file attached on a record's page is offered there and downloads as sent", %{record: record, mark: mark} do
        file = upload("file-" <> mark)
        assert :ok = #{web}.Operations.submit(:#{operation.slug}, %{"id" => record.id, "#{field}" => file}, @visitor)

        {200, page} = get_as(@visitor, "#{path(entity)}/" <> record.id)
        assert page =~ ~s(href="#{path(entity)}/\#{record.id}/files/#{field}")

        assert {200, "file-" <> ^mark} = get_as(@visitor, "#{path(entity)}/" <> record.id <> "/files/#{field}")
      end

      test "another visitor cannot download it", %{record: record, mark: mark} do
        file = upload("file-" <> mark)
        assert :ok = #{web}.Operations.submit(:#{operation.slug}, %{"id" => record.id, "#{field}" => file}, @visitor)

        {status, body} = get_as("another-visitor", "#{path(entity)}/" <> record.id <> "/files/#{field}")
        assert status == 404
        refute body =~ "file-" <> mark
      end

      test "a file over the limit is refused with a message", %{record: record} do
        file = upload(:binary.copy("x", #{max + 1}))

        assert {:refused, [_ | _]} =
                 #{web}.Operations.submit(:#{operation.slug}, %{"id" => record.id, "#{field}" => file}, @visitor)
      end

      defp upload(data) do
        path = Plug.Upload.random_file!("files-test")
        File.write!(path, data)
        %Plug.Upload{path: path, filename: #{inspect(filename)}, content_type: #{inspect(content_type)}}
      end

      defp get_as(visitor, path) do
        conn = build_conn() |> Plug.Test.init_test_session(%{visitor_id: visitor}) |> get(path)
        {conn.status, conn.resp_body}
      rescue
        error in Plug.Conn.WrapperError -> {Plug.Exception.status(error.reason), ""}
        error -> {Plug.Exception.status(error), ""}
      end
    end
    """
    |> Code.format_string!()
    |> IO.iodata_to_binary()
    |> Kernel.<>("\n")
  end

  defp assignee_tests(app, names, pages) do
    for entity <- pages,
        Traits.assignee?(entity),
        into: %{},
        do:
          {"test/#{app}_web/records/#{table(entity)}_assignee_test.exs",
           assignee_test(app, names, entity)}
  end

  defp assignee_test(app, names, entity) do
    web = inspect(names.web)
    accounts = Macro.camelize(to_string(app)) <> ".Accounts"
    module = Naming.module(app, entity["name"])
    slug = Traits.assign(entity)
    assigned = name(entity) <> "_assigned"

    """
    defmodule #{web}.Records.#{Macro.camelize(table(entity))}AssigneeTest do
      use ExUnit.Case, async: false

      @record #{module}

      setup do
        owner = Ecto.Adapters.SQL.Sandbox.start_owner!(#{inspect(names.repo)}, shared: true)
        on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(owner) end)

        [me, colleague, outsider] = Enum.map(~w(me colleague outsider), &user!/1)
        {:ok, %{organization_id: organization}} = #{accounts}.Teams.create(me, "Team")
        {:ok, _elsewhere} = #{accounts}.Teams.create(outsider, "Elsewhere")

        Ash.Seed.seed!(#{accounts}.Membership, %{
          user_id: colleague.id,
          organization_id: organization,
          role: "member"
        })

        record =
          Ash.Seed.seed!(
            @record,
            Map.merge(#{web}.Samples.required(@record), %{organization_id: organization}),
            tenant: organization
          )

        %{
          me: who(me, organization),
          colleague: who(colleague, organization),
          outsider: outsider,
          organization: organization,
          record: record
        }
      end

      test "a row assigned to me is in my assigned view and not in another member's", context do
        %{me: me, colleague: colleague, record: record} = context
        assert :ok = #{web}.Operations.submit(:#{slug}, %{"id" => record.id, "assignee_id" => me.user.id}, me)

        assert Enum.map(#{web}.Records.#{assigned}(me).rows, & &1.id) == [record.id]
        assert #{web}.Records.#{assigned}(colleague).rows == []
      end

      test "an assignee outside the organization is refused, and the row keeps its assignee", context do
        %{me: me, colleague: colleague, outsider: outsider, record: record} = context
        assert :ok = #{web}.Operations.submit(:#{slug}, %{"id" => record.id, "assignee_id" => colleague.user.id}, me)

        assert {:refused, [_ | _]} =
                 #{web}.Operations.submit(:#{slug}, %{"id" => record.id, "assignee_id" => outsider.id}, me)

        kept = Ash.get!(@record, record.id, tenant: context.organization, authorize?: false)
        assert kept.assignee_id == colleague.user.id
      end

      defp user!(name) do
        email = name <> "-" <> Integer.to_string(System.unique_integer([:positive])) <> "@example.com"
        Ash.Seed.seed!(#{accounts}.User, Map.merge(#{web}.Samples.required(#{accounts}.User), %{email: email, hashed_password: "never-signs-in"}))
      end

      defp who(user, organization), do: %{user: user, organization_id: organization, visitor_id: nil}
    end
    """
    |> Code.format_string!()
    |> IO.iodata_to_binary()
    |> Kernel.<>("\n")
  end

  defp board_test(app, names, entity) do
    %{field: field, values: [first, second | _]} = Traits.stages(entity)
    web = inspect(names.web)
    module = Naming.module(app, entity["name"])
    slug = Traits.move(entity)

    """
    defmodule #{web}.Records.#{Macro.camelize(table(entity))}BoardTest do
      use ExUnit.Case, async: false

      import Phoenix.ConnTest

      @endpoint #{web}.Endpoint
      @visitor "board-test-visitor"

      setup do
        owner = Ecto.Adapters.SQL.Sandbox.start_owner!(#{inspect(names.repo)}, shared: true)
        on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(owner) end)
        record = #{web}.Samples.seed!(#{module}, %{visitor_id: @visitor, #{label(entity)}: "board-" <> Integer.to_string(System.unique_integer([:positive])), #{field}: :#{first}})
        %{record: record}
      end

      test "a move puts the row in its new column, and its page shows the move", %{record: record} do
        assert :ok = #{web}.Operations.submit(:#{slug}, %{"id" => record.id, "#{field}" => "#{second}"}, @visitor)

        [_before, column] = String.split(html("#{path(entity)}/board"), ~s(id="stage-#{second}"))
        [column | _after] = String.split(column, "</section>")
        assert column =~ record.#{label(entity)}

        assert html("#{path(entity)}/" <> record.id) =~ "#{first} → #{second}"
      end

      test "a stage the field does not have is refused, and the row stays where it was", %{record: record} do
        assert {:refused, [_ | _]} = #{web}.Operations.submit(:#{slug}, %{"id" => record.id, "#{field}" => "nowhere"}, @visitor)
        assert Ash.get!(#{module}, record.id, authorize?: false).#{field} == :#{first}
        refute html("#{path(entity)}/" <> record.id) =~ "→ nowhere"
      end

      defp html(path) do
        build_conn()
        |> Plug.Test.init_test_session(%{visitor_id: @visitor})
        |> get(path)
        |> html_response(200)
      end
    end
    """
    |> Code.format_string!()
    |> IO.iodata_to_binary()
    |> Kernel.<>("\n")
  end

  defp test_source(app, names, plan, entity) do
    children =
      for {_relation, child, _key} = related <- related(plan, entity),
          seedable?(child),
          do: related

    owned? =
      Plan.scope(entity) == "visitor" and
        Enum.any?(plan.operations, &(&1["entity"] == entity["name"]))

    if seedable?(entity), do: render_test(app, names, entity, children, owned?)
  end

  defp seedable?(entity) do
    label = label(entity)

    Plan.scope(entity) in ~w(visitor public) and
      Enum.any?(
        entity["fields"] || [],
        &(&1["name"] == label and &1["type"] in [nil, "string", "text"])
      )
  end

  defp render_test(app, names, entity, children, owned?) do
    module = Naming.module(app, entity["name"])
    page = ~s("#{path(entity)}/" <> record.id)

    seeded =
      Enum.map_join(children, "", fn {_relation, child, key} ->
        link =
          case path(child) do
            nil -> ""
            at -> "\n      assert html =~ ~s(href=\"#{at}/\#{row.id}\")"
          end

        """

            for n <- 1..2 do
              row = seed!(#{Naming.module(app, child["name"])}, %{#{label(child)}: "#{table(child)}-\#{n}-" <> mark, #{key}: record.id})
              html = html(@visitor, #{page})
              assert html =~ row.#{label(child)}#{link}
            end
        """
      end)

    others =
      if owned?,
        do: """
            assert {404, body} = status("another-visitor", #{page})
            refute body =~ "record-" <> mark

        """,
        else: ""

    """
    defmodule #{inspect(names.web)}.Records.#{Macro.camelize(table(entity))}Test do
      use ExUnit.Case, async: false

      import Phoenix.ConnTest

      @endpoint #{inspect(names.web)}.Endpoint
      @visitor "record-test-visitor"

      setup do
        owner = Ecto.Adapters.SQL.Sandbox.start_owner!(#{inspect(names.repo)}, shared: true)
        on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(owner) end)
        %{mark: Integer.to_string(System.unique_integer([:positive]))}
      end

      test "a record's page shows its fields and the rows that belong to it", %{mark: mark} do
        record = seed!(#{module}, %{#{label(entity)}: "record-" <> mark})
        assert html(@visitor, #{page}) =~ "record-" <> mark
    #{seeded}  end

      test "another visitor's record is not found, and nothing of it is shown", %{mark: mark} do
        record = seed!(#{module}, %{#{label(entity)}: "record-" <> mark})

    #{others}    assert {404, _body} = status(@visitor, "#{path(entity)}/" <> Ecto.UUID.generate())
      end

      defp seed!(resource, attrs) do
        owner = if Ash.Resource.Info.attribute(resource, :visitor_id), do: %{visitor_id: @visitor}, else: %{}
        #{inspect(names.web)}.Samples.seed!(resource, Map.merge(owner, attrs))
      end

      defp html(visitor, path), do: visitor |> request(path) |> html_response(200)

      defp status(visitor, path) do
        conn = request(visitor, path)
        {conn.status, conn.resp_body}
      rescue
        error in Plug.Conn.WrapperError -> {Plug.Exception.status(error.reason), ""}
        error -> {Plug.Exception.status(error), ""}
      end

      defp request(visitor, path) do
        build_conn()
        |> Plug.Test.init_test_session(%{visitor_id: visitor})
        |> get(path)
      end
    end
    """
    |> Code.format_string!()
    |> IO.iodata_to_binary()
    |> Kernel.<>("\n")
  end
end
