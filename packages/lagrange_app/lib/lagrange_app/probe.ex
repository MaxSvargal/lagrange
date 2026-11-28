defmodule LagrangeApp.Probe do
  @moduledoc """
  Drives an application as a visitor would, through its endpoint and never a
  socket (`agents/FR-315`). Every operation `<App>Web.Operations.operations/0`
  lists is submitted filled from a seeded row, with each required input blank,
  and, for an update or a delete, aimed at another visitor's row; every page
  the router serves is looked for by following links from `/`. With accounts
  (`agents/FR-319`) it signs two people up, aims each operation and read
  action at the second person's or organization's row, and submits each
  operation the role matrix denies as a person holding that role. Prints one
  JSON object per finding and a last
  `{"probed": slugs, "required": %{slug => inputs}, "pages": paths}` line.
  Every write runs in a sandboxed transaction that is rolled back.
  """
  @moduledoc tier: :public

  @compile {:no_warn_undefined,
            [
              Ecto.Adapters.SQL.Sandbox,
              LazyHTML,
              Phoenix.ConnTest,
              Phoenix.LiveViewTest,
              Phoenix.Router,
              Plug.Conn
            ]}

  alias LagrangeApp.Probe.{Form, Rule}

  @leaves ["/sign-out"]

  @doc "The shell command that probes the application from its root."
  def command, do: ~s{mix run --no-start -e "LagrangeApp.Probe.main()"}

  @doc "Starts the application, probes it and prints the findings."
  def main do
    plan = plan()
    start(plan)
    ExUnit.start(autorun: false, formatters: [])
    :persistent_term.put({__MODULE__, :plan}, plan)

    Code.eval_quoted(
      quote do
        defmodule LagrangeApp.Probe.Run do
          use ExUnit.Case

          @tag timeout: :infinity
          test "probe" do
            LagrangeApp.Probe.report(:persistent_term.get({LagrangeApp.Probe, :plan}))
          rescue
            error ->
              IO.puts(
                :stderr,
                "the probe crashed: " <> Exception.format(:error, error, __STACKTRACE__)
              )

              reraise error, __STACKTRACE__
          end
        end
      end
    )

    case ExUnit.run() do
      %{failures: 0} -> :ok
      _crashed -> System.halt(2)
    end
  end

  @doc "What the probe reads off the running project: its modules, pages and operations."
  def plan do
    app = Mix.Project.config()[:app]
    names = LagrangeApp.Naming.names(to_string(app))
    repo = if Code.ensure_loaded?(names.repo), do: names.repo

    %{
      app: app,
      web: names.web,
      endpoint: Module.concat(names.web, Endpoint),
      repo: repo,
      accounts: Module.concat([Macro.camelize(to_string(app)), "Accounts"])
    }
  end

  defp start(plan) do
    quiet_logger()
    Application.put_env(:phoenix, :serve_endpoints, false)

    Application.put_env(
      plan.app,
      plan.endpoint,
      Keyword.merge(Application.get_env(plan.app, plan.endpoint, []),
        server: false,
        code_reloader: false,
        debug_errors: false,
        watchers: []
      )
    )

    if plan.repo do
      Application.put_env(
        plan.app,
        plan.repo,
        Keyword.merge(Application.get_env(plan.app, plan.repo, []),
          pool: Ecto.Adapters.SQL.Sandbox,
          pool_size: 2
        )
      )
    end

    {:ok, _started} = Application.ensure_all_started(plan.app)
  end

  @doc "Probes the started application and prints what it found."
  def report(plan) do
    Process.flag(:trap_exit, true)

    if plan.repo do
      :ok = Ecto.Adapters.SQL.Sandbox.checkout(plan.repo)
      Ecto.Adapters.SQL.Sandbox.mode(plan.repo, {:shared, self()})
    end

    {probe, operations} = started(plan)

    findings =
      navigation(probe) ++
        Enum.flat_map(operations, &operation(probe, &1)) ++
        reads(probe, operations) ++
        roles(probe, operations) ++ plans(probe, operations) ++ empty(probe, operations)

    Enum.each(findings, &IO.puts(JSON.encode!(ruled(&1))))

    IO.puts(
      JSON.encode!(%{
        "probed" => Enum.map(operations, &to_string(&1.slug)),
        "required" => Map.new(operations, &{to_string(&1.slug), required(&1.entity, inputs(&1))}),
        "pages" => probe.pages
      })
    )
  end

  @doc """
  The findings of the operation `slug` in the started application, whose
  repository the caller has checked out: what a generated operation test
  asserts is empty.
  """
  def findings(slug, plan \\ plan()) do
    {probe, operations} = started(plan)
    operations = Enum.filter(operations, &(to_string(&1.slug) == to_string(slug)))
    driven = Enum.map(operations, &driven(probe, &1))

    findings =
      (Enum.flat_map(driven, &elem(&1, 1)) ++
         reads(probe, operations) ++ roles(probe, operations))
      |> Enum.reject(&(&1["check"] in ["not_covered", "not_probed"]))
      |> Enum.map(&ruled/1)

    {Enum.flat_map(driven, &elem(&1, 0)), findings}
  end

  defp ruled(finding) do
    Map.merge(finding, %{
      "rule" => Rule.rule(finding),
      "expected" => Rule.expected(finding),
      "fix" => Rule.fix(finding)
    })
  end

  defp tried(fields) do
    for {key, value} <- fields, value not in [nil, "", %{}], into: %{}, do: {key, value}
  end

  defp started(plan) do
    {pages, live?, records} = pages(Module.concat(plan.web, Router))
    operations = operations(plan.web)
    started = %{endpoint: plan.endpoint, live?: live?, pages: pages, records: records}
    probe = people(Map.put(started, :accounts, nil), plan)
    {Map.put(probe, :billing, billing(probe, plan, operations)), operations}
  end

  defp operations(web) do
    module = Module.concat(web, Operations)

    if Code.ensure_loaded?(module) and function_exported?(module, :operations, 0),
      do: module.operations(),
      else: []
  end

  defp inputs(%{kind: :delete}), do: []
  defp inputs(operation), do: Enum.map(operation.inputs, &to_string/1)

  defp pages(router) do
    routes =
      if Code.ensure_loaded?(router),
        do: Enum.filter(Phoenix.Router.routes(router), &(&1.verb == :get)),
        else: []

    served =
      for %{path: path} <- routes,
          not String.starts_with?(path, ["/dev", "/live", "/assets", "/phoenix"]),
          uniq: true,
          do: path

    {records, pages} = Enum.split_with(served, &param?/1)
    {pages, Enum.any?(routes, &(&1.plug == Phoenix.LiveView.Plug)), records}
  end

  @doc "Whether `name` must be given: not nil, no default, not generated."
  def required?(resource, name) do
    case Ash.Resource.Info.attribute(resource, name) do
      %{allow_nil?: false, default: nil, generated?: false, primary_key?: false} -> true
      _optional -> false
    end
  end

  defp required(resource, inputs),
    do: Enum.filter(inputs, &required?(resource, key(&1)))

  defp key(name) do
    String.to_existing_atom(name)
  rescue
    ArgumentError -> name
  end

  # --- navigation ----------------------------------------------------------

  defp navigation(probe) do
    starts =
      if probe.accounts, do: [conn(probe), Phoenix.ConnTest.build_conn()], else: [conn(probe)]

    {reached, links, broken} =
      Enum.reduce(starts, {MapSet.new(), %{}, %{}}, fn start, {reached, links, broken} ->
        {seen, found, failed} = walk(probe, start, ["/"], {MapSet.new(), %{}, %{}})

        {MapSet.union(reached, seen),
         Map.merge(links, found, fn _path, a, b -> Enum.uniq(a ++ b) end),
         Map.merge(broken, failed)}
      end)

    missed = missed(probe, starts, reached, links)

    dead =
      for {from, hrefs} <- Enum.sort(links), href <- hrefs, said = broken[href] do
        %{
          "check" => "link",
          "page" => from,
          "link" => href,
          "tried" => %{"element" => ~s(a[href="#{href}"]), "event" => "follow"},
          "said" => "the link to #{href} on #{from} opens a page that #{said}"
        }
      end

    missed ++ dead
  end

  defp missed(probe, starts, reached, links) do
    for path <- probe.pages -- @leaves,
        not MapSet.member?(reached, path),
        not refused?(probe, starts, path) do
      missed_by = Enum.sort(for {from, hrefs} <- links, path not in hrefs, do: from)
      followed = Enum.join(missed_by, ", ")

      %{
        "check" => "navigation",
        "page" => path,
        "missed_by" => missed_by,
        "tried" => %{"element" => "every link on #{followed}", "event" => "follow"},
        "said" =>
          "no link on #{followed} leads to #{path}, so a visitor starting at / cannot reach it"
      }
    end
  end

  defp refused?(probe, starts, path) do
    Enum.all?(
      starts,
      &match?({:ok, %{status: status}} when status in [401, 403], visit(probe, &1, path))
    )
  end

  defp walk(_probe, _start, [], found), do: found

  defp walk(probe, start, [path | queue], {reached, links, broken}) do
    cond do
      MapSet.member?(reached, path) ->
        walk(probe, start, queue, {reached, links, broken})

      path in @leaves ->
        walk(probe, start, queue, {MapSet.put(reached, path), links, broken})

      true ->
        reached = MapSet.put(reached, path)

        {hrefs, broken} =
          case visit(probe, start, path) do
            {:ok, %{status: status}} when status in [404, 405, 410] ->
              {[], Map.put(broken, path, "answered #{status}")}

            {:ok, conn} ->
              {hrefs(conn.resp_body), broken}

            {:raised, said} ->
              {[], Map.put(broken, path, "failed: #{said}")}
          end

        walk(probe, start, queue ++ hrefs, {reached, Map.put(links, path, hrefs), broken})
    end
  end

  defp empty(probe, operations) do
    operations |> Enum.map(& &1.entity) |> Enum.uniq() |> Enum.each(&cleared/1)

    for path <- probe.pages -- @leaves, said = empty_page(probe, path) do
      %{
        "check" => "empty",
        "page" => path,
        "tried" => %{"element" => path, "event" => "visit"},
        "said" => "with nothing saved, opening #{path} #{said}"
      }
    end
  end

  defp empty_page(probe, path) do
    case visit(probe, conn(probe), path) do
      {:raised, said} ->
        "failed: #{said}"

      {:ok, conn} ->
        case Form.framework(conn.resp_body) do
          nil -> nil
          text -> "shows the error text #{inspect(text)}"
        end
    end
  end

  defp cleared(resource) do
    resource
    |> Ash.read!(authorize?: false)
    |> Enum.each(&Ash.destroy(&1, authorize?: false))
  rescue
    _undeletable -> :ok
  end

  defp hrefs(html) do
    html
    |> LazyHTML.from_document()
    |> LazyHTML.query("a[href]")
    |> LazyHTML.attribute("href")
    |> Enum.flat_map(fn href ->
      case URI.parse(href) do
        %URI{scheme: nil, host: nil, path: "/" <> _ = path} -> [path]
        _elsewhere -> []
      end
    end)
    |> Enum.uniq()
  end

  # --- operations ----------------------------------------------------------

  defp operation(probe, operation), do: probe |> driven(operation) |> elem(1)

  defp driven(probe, operation) do
    if toggle?(operation), do: toggled(probe, operation), else: formed(probe, operation)
  end

  defp toggle?(%{kind: :update, entity: resource} = operation) do
    case inputs(operation) do
      [] -> false
      inputs -> Enum.all?(inputs, &match?(%{type: Ash.Type.Boolean}, field(resource, &1)))
    end
  end

  defp toggle?(_operation), do: false

  defp toggled(probe, operation) do
    slug = to_string(operation.slug)
    resource = operation.entity
    [input | _more] = inputs(operation)
    base = %{"check" => "toggle", "operation" => slug, "field" => input}
    own_row(probe, resource)
    selector = toggle_selector(probe, slug, input)

    case form_page(probe, selector) do
      nil ->
        {[],
         [
           Map.merge(base, %{
             "tried" => %{"element" => selector, "event" => "visit"},
             "said" =>
               "none of the pages #{Enum.join(probe.pages, ", ")} has a control that toggles #{input}"
           })
         ]}

      {page, node} ->
        id = toggle_id(probe, node)
        element = %{"element" => toggle_name(probe, page, node, input), "event" => "click"}
        base = Map.merge(base, %{"page" => page, "tried" => element})

        {["toggle"],
         List.wrap(flipped(probe, resource, base, node, id)) ++
           List.wrap(toggle_other(probe, resource, base, input))}
    end
  end

  defp flipped(probe, resource, base, node, id) do
    input = base["field"]
    name = key(input)
    params = toggle_params(probe, input, node, id)
    base = Map.update!(base, "tried", &tried(Map.merge(&1, %{"params" => params, "row" => id})))
    clicked = ~s(clicking "#{base["tried"]["element"]}" on row #{id} of #{base["page"]})

    with {:ok, row} <- Ash.get(resource, id, opts(resource)),
         was = Map.get(row, name) == true,
         {:answered, _answer} <- click(probe, base, node, params),
         {:ok, now} <- Ash.get(resource, id, opts(resource)),
         {:saved, true} <- {:saved, Map.get(now, name) == not was},
         {:ok, landed} <- visit(probe, conn(probe), base["page"]),
         {:shown, true} <- {:shown, toggled?(probe, landed.resp_body, base, id) == not was} do
      nil
    else
      {:raised, said} ->
        Map.merge(base, %{"response" => "server error", "said" => "#{clicked} failed: #{said}"})

      {:saved, false} ->
        Map.merge(base, %{
          "response" => "not saved",
          "said" => "#{clicked} left #{input} unchanged in the database"
        })

      {:shown, false} ->
        Map.merge(base, %{
          "response" => "gone on reload",
          "said" =>
            "#{clicked} saved #{input}, but after a reload the page shows it as before the click"
        })

      _unreadable ->
        nil
    end
  end

  defp toggle_params(%{live?: true}, input, node, id),
    do: %{"id" => id, input => attribute(node, "phx-value-#{input}")}

  defp toggle_params(_probe, input, node, _id) do
    pressed =
      for value <- LazyHTML.attribute(LazyHTML.query(node, ~s(button[name="#{input}"])), "value"),
          do: {input, value}

    Map.new(Form.pairs(Form.controls(node)) ++ pressed)
  end

  defp toggle_name(%{live?: true} = probe, page, node, _input) do
    with id when id != "" <- attribute(node, "id"),
         {:ok, conn} <- visit(probe, conn(probe), page),
         label when label != "" <-
           conn.resp_body
           |> LazyHTML.from_document()
           |> LazyHTML.query(~s(label[for="#{id}"]))
           |> words() do
      label
    else
      _unlabelled -> named(node, ~s([phx-value-id="#{attribute(node, "phx-value-id")}"]))
    end
  end

  defp toggle_name(_probe, _page, node, input),
    do: named(LazyHTML.query(node, ~s(button[name="#{input}"])), ~s(button[name="#{input}"]))

  defp named(node, selector) do
    Enum.find(
      [attribute(node, "aria-label"), words(node), attribute(node, "value")],
      selector,
      &(&1 != "")
    )
  end

  defp words(node), do: node |> LazyHTML.text() |> String.split() |> Enum.join(" ")

  defp toggle_selector(%{live?: true}, slug, input),
    do: ~s([phx-click="#{slug}"][phx-value-#{input}])

  defp toggle_selector(_probe, slug, input) do
    form = ~s<form[action="#{LagrangeApp.Naming.operation_path(slug)}"]>
    ~s<#{form}:has(button[name="#{input}"]), #{form}:has(input[type="hidden"][name="#{input}"])>
  end

  defp toggle_id(%{live?: true}, node), do: attribute(node, "phx-value-id")

  defp toggle_id(_probe, node),
    do: node |> LazyHTML.query(~s(input[name="id"])) |> attribute("value")

  defp row_toggle(%{live?: true}, base, id),
    do: ~s([phx-click="#{base["operation"]}"][phx-value-id="#{id}"][phx-value-#{base["field"]}])

  defp row_toggle(_probe, base, id),
    do:
      ~s<form[action="#{LagrangeApp.Naming.operation_path(base["operation"])}"]:has(input[name="id"][value="#{id}"])>

  defp click(%{live?: true} = probe, base, _node, %{"id" => id}) do
    with {:ok, conn} <- visit(probe, conn(probe), base["page"]),
         {:ok, view, _html} <- Phoenix.LiveViewTest.__live__(conn, nil, on_error: :ignore) do
      html =
        view
        |> Phoenix.LiveViewTest.element(row_toggle(probe, base, id))
        |> Phoenix.LiveViewTest.render_click()

      {:answered, %{html: html}}
    end
  rescue
    error -> {:raised, Exception.message(error)}
  catch
    :exit, reason -> {:raised, exit_message(reason)}
  end

  defp click(probe, base, node, params) do
    selector = toggle_selector(probe, base["operation"], base["field"])

    selector =
      case attribute(node, "id") do
        "" -> selector
        form -> ~s(form[id="#{form}"])
      end

    submit(probe, %{page: base["page"], selector: selector}, Map.to_list(params), %{})
  end

  defp toggled?(probe, html, base, id) do
    node = html |> LazyHTML.from_document() |> LazyHTML.query(row_toggle(probe, base, id))

    if probe.live?,
      do: LazyHTML.attribute(node, "checked") != [],
      else:
        attribute(LazyHTML.query(node, ~s(button[name="#{base["field"]}"])), "aria-pressed") ==
          "true" or LazyHTML.query(node, ~s(input[type="checkbox"][checked])) |> Enum.any?()
  end

  defp toggle_other(probe, resource, base, input) do
    {check, whose} = other(probe, resource)
    name = key(input)

    case foreign_row(probe, resource) do
      {:ok, row, opts} ->
        params = %{"id" => to_string(row.id), input => to_string(Map.get(row, name) != true)}
        send_event(probe, conn(probe), base["page"], base["operation"], params)
        tried = Map.merge(base["tried"], foreign(row, params, whose))

        case Ash.get(resource, row.id, opts) do
          {:ok, now} when now.__struct__ == row.__struct__ ->
            if same?(row, now, [input]),
              do: nil,
              else:
                Map.merge(base, %{
                  "check" => check,
                  "response" => "changed",
                  "tried" => tried,
                  "said" =>
                    "clicking it with the id of #{whose} #{inspect(resource)} #{row.id} changed its #{input}"
                })

          _gone ->
            nil
        end

      :unscoped ->
        Map.merge(base, %{
          "check" => check,
          "response" => "unscoped",
          "said" => "#{inspect(resource)} has no visitor_id, so any visitor can update any row"
        })

      :no_row ->
        nil
    end
  end

  defp foreign(row, params, whose) do
    %{
      "params" => params,
      "row" => to_string(row.id),
      "visitor" => String.replace_suffix(whose, "'s", "")
    }
  end

  defp formed(probe, operation) do
    slug = to_string(operation.slug)
    resource = operation.entity
    inputs = inputs(operation)
    op = %{"slug" => slug, "kind" => to_string(operation.kind), "inputs" => inputs}
    selector = selector(probe, slug)

    if operation.kind in [:update, :delete], do: own_row(probe, resource)

    case form_page(probe, selector, parents(resource)) do
      nil when probe.live? and operation.kind == :delete ->
        clicked(probe, operation)

      nil ->
        {[],
         [
           %{
             "check" => "form",
             "operation" => slug,
             "tried" => %{"element" => selector, "event" => "visit"},
             "said" => "none of the pages #{Enum.join(probe.pages, ", ")} has a form for #{slug}"
           }
         ]}

      {page, node} ->
        controls = Form.controls(node)
        seeded = seeded(resource, inputs)
        element = submit_name(node, selector)
        {foreign, readable} = foreign_ids(probe, resource, controls)

        form = %{
          page: page,
          selector: selector,
          event: slug,
          controls: controls,
          element: element
        }

        variants =
          Form.variants(controls, &sample(resource, seeded, &1),
            required?: &required_field?(resource, &1),
            limit: &limit(resource, &1),
            typed?: &typed?(resource, &1),
            foreign: foreign
          )
          |> Enum.reject(&(operation.kind == :delete and &1.variant == "twice"))

        {Enum.map(variants, & &1.variant),
         unsent(op, form, resource) ++
           not_covered(op, page, controls) ++
           not_probed(op, page, readable) ++
           Enum.flat_map(variants, &submission(probe, op, resource, form, &1)) ++
           others(probe, op, resource, form)}
    end
  end

  defp clicked(probe, operation) do
    slug = to_string(operation.slug)
    base = %{"check" => "delete", "operation" => slug}
    selector = ~s([phx-click="#{slug}"][phx-value-id])

    case form_page(probe, selector) do
      nil ->
        {[],
         [
           Map.merge(base, %{
             "tried" => %{"element" => selector, "event" => "visit"},
             "said" =>
               "none of the pages #{Enum.join(probe.pages, ", ")} has a form or button for #{slug}"
           })
         ]}

      {page, node} ->
        id = attribute(node, "phx-value-id")
        tried = %{"element" => named(node, selector), "event" => "click"}
        base = Map.merge(base, %{"page" => page, "tried" => tried})

        {["click"],
         List.wrap(deleted(probe, operation.entity, base, id)) ++
           List.wrap(delete_other(probe, operation.entity, base))}
    end
  end

  defp deleted(probe, resource, base, id) do
    base = Map.update!(base, "tried", &Map.merge(&1, %{"params" => %{"id" => id}, "row" => id}))
    clicked = ~s(clicking "#{base["tried"]["element"]}" on row #{id} of #{base["page"]})

    try do
      delete_row(probe, resource, base, id, clicked)
    rescue
      error ->
        Map.merge(base, %{
          "response" => "server error",
          "said" => "#{clicked} failed: #{Exception.message(error)}"
        })
    catch
      :exit, reason ->
        Map.merge(base, %{
          "response" => "server error",
          "said" => "#{clicked} failed: #{exit_message(reason)}"
        })
    end
  end

  defp delete_row(probe, resource, base, id, clicked) do
    with {:ok, conn} <- visit(probe, conn(probe), base["page"]),
         {:ok, view, _html} <- Phoenix.LiveViewTest.__live__(conn, nil, on_error: :ignore) do
      view
      |> Phoenix.LiveViewTest.element(
        ~s([phx-click="#{base["operation"]}"][phx-value-id="#{id}"])
      )
      |> Phoenix.LiveViewTest.render_click()

      case Ash.get(resource, id, opts(resource)) do
        {:ok, _kept} ->
          Map.merge(base, %{
            "response" => "not deleted",
            "said" => "#{clicked} left the row in the database"
          })

        _gone ->
          nil
      end
    else
      _unreadable -> nil
    end
  end

  defp delete_other(probe, resource, base) do
    {check, whose} = other(probe, resource)

    case foreign_row(probe, resource) do
      {:ok, row, opts} ->
        params = %{"id" => to_string(row.id)}
        send_event(probe, conn(probe), base["page"], base["operation"], params)

        case Ash.get(resource, row.id, opts) do
          {:ok, _kept} ->
            nil

          _gone ->
            Map.merge(base, %{
              "check" => check,
              "response" => "deleted",
              "tried" => Map.merge(base["tried"], foreign(row, params, whose)),
              "said" =>
                "clicking it with the id of #{whose} #{inspect(resource)} #{row.id} deleted that row"
            })
        end

      :unscoped ->
        Map.merge(base, %{
          "check" => check,
          "response" => "unscoped",
          "said" => "#{inspect(resource)} has no visitor_id, so any visitor can delete any row"
        })

      :no_row ->
        nil
    end
  end

  defp unsent(%{"kind" => "create"} = op, form, resource) do
    sent = MapSet.new(form.controls, & &1.field)

    strays =
      for %{field: field, name: name} <- form.controls,
          field not in op["inputs"] and field not in ~w(_csrf_token _page),
          do: name

    for input <- required(resource, op["inputs"]), not MapSet.member?(sent, input) do
      %{
        "check" => "form",
        "operation" => op["slug"],
        "page" => form.page,
        "field" => input,
        "strays" => strays,
        "tried" => %{"element" => form.element, "event" => "visit"},
        "said" =>
          "the #{op["slug"]} form on #{form.page} has no input for #{input}, which a #{op["slug"]} requires"
      }
    end
  end

  defp unsent(_op, _form, _resource), do: []

  defp not_covered(op, page, controls) do
    for %{labelled: false, name: name} <- controls do
      %{
        "check" => "not_covered",
        "operation" => op["slug"],
        "page" => page,
        "control" => name,
        "tried" => %{"element" => ~s([name="#{name}"]), "event" => "visit"},
        "said" => "the #{name} input of the #{op["slug"]} form on #{page} has no label"
      }
    end
  end

  defp not_probed(op, page, relations) do
    for relation <- relations do
      %{
        "check" => "not_probed",
        "operation" => op["slug"],
        "page" => page,
        "relation" => relation,
        "tried" => %{"element" => ~s([name="#{relation}"]), "event" => "visit"},
        "said" => "relation not probed: every other owner's row is readable"
      }
    end
  end

  defp submit_name(form, selector) do
    form
    |> LazyHTML.query(~s<button[type="submit"], button:not([type]), input[type="submit"]>)
    |> Enum.take(1)
    |> Enum.map(&named(&1, selector))
    |> List.first(selector)
  end

  defp others(probe, %{"kind" => kind} = op, resource, form) when kind in ["update", "delete"] do
    own_row(probe, resource)

    filled =
      Form.pairs(
        form.controls,
        hd(Form.variants(form.controls, &sample(resource, %{}, &1))).overrides
      )

    List.wrap(other_visitor(probe, op, resource, form, Map.new(filled)))
  end

  defp others(_probe, _op, _resource, _form), do: []

  defp submission(probe, op, resource, form, variant) do
    if op["kind"] in ["update", "delete"], do: own_row(probe, resource)
    pairs = Form.pairs(form.controls, variant.overrides)
    before = count(resource)
    unticked = unticked(op, form, variant)
    falses = unticked && falses(resource, unticked)
    times = if variant.variant == "twice", do: 2, else: 1
    outcome = Enum.reduce(1..times, nil, fn _time, _last -> submit(probe, form, pairs, %{}) end)
    saved? = op["kind"] == "create" and count(resource) > before
    base = submitted(op, form, variant, Map.new(pairs))
    told = "submitting the #{op["slug"]} form on #{form.page} #{filled(variant)}"

    case outcome do
      {:raised, said} ->
        [
          Map.merge(base, %{"response" => "server error", "said" => "#{told}, it failed: #{said}"})
        ]

      {:answered, answer} ->
        typed =
          for {name, value} <- variant.overrides, is_binary(value), into: %{}, do: {name, value}

        ticked =
          if saved? and is_binary(unticked) and falses(resource, unticked) == falses,
            do: [{"saved ticked", "#{unticked} was saved as true"}],
            else: []

        for {response, said} <-
              answered(answer, op, variant, typed, saved?) ++
                ticked ++ reload(probe, answer, op, variant, typed),
            do: Map.merge(base, %{"response" => response, "said" => "#{told}, #{said}"})
    end
  end

  defp submitted(op, form, variant, values) do
    %{
      "check" => "submit",
      "operation" => op["slug"],
      "page" => form.page,
      "variant" => variant.variant,
      "control" => variant.control,
      "values" => values,
      "tried" =>
        tried(%{
          "element" => form.element,
          "event" => "submit",
          "params" => values,
          "row" => values["id"]
        })
    }
  end

  defp filled(%{variant: "filled"}), do: "filled in"
  defp filled(%{variant: "twice"}), do: "filled in, twice in a row"
  defp filled(%{variant: "unchecked", control: control}), do: "with #{control} unticked"
  defp filled(%{variant: "blank", control: control}), do: "with #{control} left blank"

  defp filled(%{variant: "too long", control: control}),
    do: "with #{control} over its length limit"

  defp filled(%{variant: "uncastable", control: control}),
    do: "with #{control} set to text that is not of its type"

  defp filled(%{variant: "foreign", control: control}),
    do: "with #{control} set to the id of another visitor's row"

  defp filled(%{variant: variant, control: control}), do: "with the #{variant} of #{control}"

  defp unticked(%{"kind" => "create"}, form, %{variant: "unchecked", control: name}) do
    case Enum.find(form.controls, &(&1.name == name)) do
      %{field: field} -> field
      nil -> nil
    end
  end

  defp unticked(_op, _form, _variant), do: nil

  defp falses(resource, field) do
    case Ash.read(resource, opts(resource)) do
      {:ok, rows} -> Enum.count(rows, &(Map.get(&1, key(field)) == false))
      _unreadable -> 0
    end
  end

  defp answered(answer, op, variant, typed, saved?) do
    refusal = refusal(answer.html)
    create? = op["kind"] == "create"

    framework =
      case Form.framework(answer.html) do
        nil -> []
        text -> [{"framework text", "the page it answered shows the error text #{inspect(text)}"}]
      end

    framework ++
      case variant.expect do
        :saved ->
          cond do
            refusal != "" ->
              [{"refused", "it was refused with #{inspect(refusal)}"}]

            create? and not saved? ->
              [{"refused", "it saved nothing and showed no error"}]

            create? and variant.variant == "filled" and not shown?(answer.html, typed) ->
              [
                {"saved, not shown",
                 "it saved, but the page it returned to shows none of #{inspect(Map.values(typed))}"}
              ]

            true ->
              []
          end

        :refused ->
          cond do
            saved? ->
              [{"saved", "it saved a row instead of refusing"}]

            match?({:left, _to}, answer.where) ->
              {:left, to} = answer.where
              [{"left the page", "it was refused and the visitor was sent to #{to}"}]

            refusal == "" ->
              [{"silent", "it saved nothing and the page shows no message saying why"}]

            true ->
              kept(answer.html, typed, variant.control)
          end

        :either ->
          cond do
            refusal != "" ->
              kept(answer.html, typed, variant.control)

            create? and not saved? and variant.variant != "twice" ->
              [{"silent", "it saved nothing and the page shows no message saying why"}]

            true ->
              []
          end
      end
  end

  defp kept(html, typed, control) do
    case Form.lost(html, typed, control) do
      [] ->
        []

      lost ->
        [
          {"lost what was typed",
           "the refused page no longer holds what was typed in #{Enum.join(lost, ", ")}"}
        ]
    end
  end

  defp reload(probe, answer, op, variant, typed) do
    case visit(probe, answer.conn, answer.address) do
      {:raised, said} ->
        [{"reload failed", "reloading #{answer.address} afterwards failed: #{said}"}]

      {:ok, %{status: status}} when status in [404, 405] ->
        [{"reload failed", "reloading #{answer.address} afterwards answered #{status}"}]

      {:ok, landed} ->
        cond do
          text = Form.framework(landed.resp_body) ->
            [
              {"framework text",
               "reloading #{answer.address} afterwards shows the error text #{inspect(text)}"}
            ]

          op["kind"] == "create" and variant.variant == "filled" and variant.expect == :saved and
            refusal(answer.html) == "" and shown?(answer.html, typed) and
              not shown?(landed.resp_body, typed) ->
            [
              {"gone on reload",
               "it saved, but #{answer.address} reloaded shows none of #{inspect(Map.values(typed))}"}
            ]

          true ->
            []
        end
    end
  end

  defp other_visitor(probe, op, resource, form, values) do
    {check, whose} = other(probe, resource)
    tried = %{"element" => form.element, "event" => "submit"}
    base = %{"check" => check, "operation" => op["slug"], "page" => form.page, "tried" => tried}

    case foreign_row(probe, resource) do
      {:ok, row, opts} ->
        aimed(probe, op, {resource, row, opts}, form, values, base, whose)

      :unscoped ->
        Map.merge(base, %{
          "response" => "unscoped",
          "said" =>
            "#{inspect(resource)} has no visitor_id, so any visitor can #{op["kind"]} any row"
        })

      :no_row ->
        nil
    end
  end

  defp aimed(probe, op, {resource, row, opts}, form, values, base, whose) do
    changed = Map.new(values, fn {name, value} -> {name, changed(value)} end)
    outcome = submit(probe, form, Enum.to_list(changed), %{"id" => to_string(row.id)})
    sent = Map.put(changed, "id", to_string(row.id))

    base =
      Map.merge(base, %{
        "values" => changed,
        "tried" => Map.merge(base["tried"], foreign(row, sent, whose))
      })

    told =
      "submitting the #{op["slug"]} form with the id of #{whose} #{inspect(resource)} #{row.id}"

    untouched? =
      case {op["kind"], Ash.get(resource, row.id, opts)} do
        {"delete", {:ok, _still_there}} -> true
        {"update", {:ok, now}} -> same?(row, now, op["inputs"])
        {_kind, _gone} -> false
      end

    case outcome do
      {:raised, said} ->
        Map.merge(base, %{"response" => "server error", "said" => "#{told} failed: #{said}"})

      _answered when untouched? ->
        nil

      _answered ->
        Map.merge(base, %{"response" => "changed", "said" => "#{told} #{op["kind"]}d that row"})
    end
  end

  # --- submitting ----------------------------------------------------------

  defp submit(%{live?: true} = probe, form, pairs, extra) do
    with {:ok, conn} <- visit(probe, conn(probe), form.page),
         {:ok, view, _html} <- Phoenix.LiveViewTest.__live__(conn, nil, on_error: :ignore) do
      params = pairs |> Form.params() |> Map.merge(extra)

      result =
        case one_form(conn.resp_body, form.selector) do
          nil ->
            Phoenix.LiveViewTest.render_submit(view, form.event, params)

          selector ->
            view
            |> Phoenix.LiveViewTest.element(selector)
            |> Phoenix.LiveViewTest.render_submit(params)
        end

      case result do
        html when is_binary(html) ->
          {:answered, %{html: html, where: :stayed, address: form.page, conn: conn}}

        {:error, {kind, %{to: to}}} when kind in [:live_redirect, :redirect] ->
          followed(probe, conn, form.page, to)
      end
    else
      {:error, reason} -> {:raised, inspect(reason)}
      {:raised, said} -> {:raised, said}
    end
  rescue
    error -> {:raised, Exception.message(error)}
  catch
    :exit, reason -> {:raised, exit_message(reason)}
  end

  defp submit(probe, form, pairs, extra) do
    with {:ok, conn} <- visit(probe, conn(probe), form.page) do
      [action] =
        conn.resp_body
        |> LazyHTML.from_document()
        |> LazyHTML.query(form.selector)
        |> LazyHTML.attribute("action")
        |> Enum.take(1)

      params = pairs |> Form.params() |> Map.merge(extra)

      posted =
        conn
        |> Phoenix.ConnTest.recycle()
        |> Phoenix.ConnTest.dispatch(probe.endpoint, :post, action, params)

      cond do
        posted.status >= 500 ->
          {:raised, "#{action} answered #{posted.status}"}

        posted.status in [404, 405] ->
          {:raised, "#{action} answered #{posted.status}"}

        posted.status in 300..399 ->
          followed(probe, posted, form.page, location(posted))

        true ->
          {:answered, %{html: posted.resp_body, where: :stayed, address: action, conn: posted}}
      end
    end
  rescue
    error -> {:raised, Exception.message(error)}
  catch
    :exit, reason -> {:raised, exit_message(reason)}
  end

  defp followed(probe, conn, page, to) do
    case visit(probe, conn, to) do
      {:ok, landed} ->
        where = if landed.request_path == page, do: :stayed, else: {:left, to}

        {:answered,
         %{html: landed.resp_body, where: where, address: landed.request_path, conn: landed}}

      {:raised, said} ->
        {:raised, said}
    end
  end

  defp visit(probe, conn, path, hops \\ 3) do
    conn =
      conn
      |> recycled()
      |> Phoenix.ConnTest.dispatch(probe.endpoint, :get, path, nil)

    cond do
      conn.status >= 500 -> {:raised, "#{path} answered #{conn.status}"}
      conn.status in 300..399 and hops > 0 -> visit(probe, conn, location(conn), hops - 1)
      true -> {:ok, conn}
    end
  rescue
    error -> {:raised, Exception.message(error)}
  end

  defp recycled(%{state: :unset} = conn), do: conn
  defp recycled(conn), do: Phoenix.ConnTest.recycle(conn)

  defp location(conn), do: conn |> Plug.Conn.get_resp_header("location") |> List.first("/")

  defp conn(probe) do
    case Process.get(:visitor) do
      nil ->
        {:ok, conn} = visit(probe, Phoenix.ConnTest.build_conn(), "/")
        Process.put(:visitor, conn)
        conn

      conn ->
        conn
    end
  end

  defp event_page(probe, slug) do
    case form_page(probe, selector(probe, slug)) do
      {page, _form} -> page
      nil -> "/"
    end
  end

  defp form_page(probe, selector, parents \\ []) do
    with nil <- form_on(probe, probe.pages -- @leaves, selector) do
      Enum.each(parents, &own_row(probe, &1))
      form_on(probe, linked(probe), selector)
    end
  end

  defp linked(%{records: []}), do: []

  defp linked(probe) do
    first = reached(probe, probe.pages -- @leaves, [])
    first ++ reached(probe, first, first)
  end

  defp reached(probe, paths, seen) do
    paths
    |> Enum.flat_map(fn path ->
      case visit(probe, conn(probe), path) do
        {:ok, %{status: 200} = conn} -> hrefs(conn.resp_body)
        _unreachable -> []
      end
    end)
    |> Enum.uniq()
    |> Enum.filter(
      &(&1 not in seen and Enum.any?(probe.records, fn route -> route?(route, &1) end))
    )
  end

  defp route?(route, path) do
    pattern = String.split(route, "/")
    segments = String.split(path, "/")

    length(pattern) == length(segments) and
      Enum.all?(Enum.zip(pattern, segments), fn {expected, given} ->
        String.starts_with?(expected, ":") or expected == given
      end)
  end

  defp parents(resource) do
    for %{type: :belongs_to, destination: destination} <-
          Ash.Resource.Info.relationships(resource),
        destination != resource,
        uniq: true,
        do: destination
  rescue
    _unreadable -> []
  end

  defp form_on(probe, paths, selector) do
    Enum.find_value(paths, fn path ->
      with {:ok, conn} <- visit(probe, conn(probe), path),
           [form | _more] <-
             conn.resp_body
             |> LazyHTML.from_document()
             |> LazyHTML.query(selector)
             |> Enum.to_list() do
        {path, form}
      else
        _absent -> nil
      end
    end)
  end

  defp one_form(html, selector) do
    case html |> LazyHTML.from_document() |> LazyHTML.query(selector) |> Enum.to_list() do
      [first, _second | _more] ->
        case attribute(first, "id") do
          "" -> nil
          id -> ~s(form[id="#{id}"])
        end

      _one_or_none ->
        selector
    end
  end

  defp selector(%{live?: true}, slug), do: ~s(form[phx-submit="#{slug}"])
  defp selector(_probe, slug), do: ~s(form[action="#{LagrangeApp.Naming.operation_path(slug)}"])

  defp refusal(html) do
    html
    |> LazyHTML.from_document()
    |> LazyHTML.query(~s([data-generated="errors"]))
    |> LazyHTML.text()
    |> String.split()
    |> Enum.join(" ")
  end

  defp shown?(html, values) do
    text = html |> LazyHTML.from_document() |> LazyHTML.text()

    values
    |> Map.values()
    |> Enum.reject(&(&1 in ["", "true", "false"]))
    |> Enum.any?(&String.contains?(text, &1))
  end

  defp attribute(node, name), do: node |> LazyHTML.attribute(name) |> List.first("")

  # --- the rows ------------------------------------------------------------

  defp sample(resource, seeded, control) do
    case field(resource, control.field) do
      nil ->
        nil

      %{type: Ash.Type.Boolean} ->
        nil

      %{type: type} = attribute when type in [Ash.Type.String, Ash.Type.CiString] ->
        text(attribute)

      %{name: name} ->
        seeded[to_string(name)] || form_value(nil, field(resource, to_string(name)))
    end
  end

  defp text(%{name: name}) do
    n = System.unique_integer([:positive])

    cond do
      String.contains?(to_string(name), "email") -> "probe#{n}@example.com"
      String.contains?(to_string(name), ["url", "link", "website"]) -> "https://example.com/#{n}"
      true -> "Probe #{n}"
    end
  end

  defp field(resource, name),
    do: Enum.find(Ash.Resource.Info.attributes(resource), &(to_string(&1.name) == name))

  defp required_field?(resource, name) do
    case field(resource, name) do
      nil -> false
      attribute -> required?(resource, attribute.name)
    end
  end

  defp limit(resource, name) do
    case field(resource, name) do
      %{type: type, constraints: constraints} when type in [Ash.Type.String, Ash.Type.CiString] ->
        constraints[:max_length]

      _other ->
        nil
    end
  end

  @typed [Ash.Type.Integer, Ash.Type.Float, Ash.Type.Decimal, Ash.Type.Date] ++
           [Ash.Type.UtcDatetime, Ash.Type.UtcDatetimeUsec, Ash.Type.NaiveDatetime]

  defp typed?(resource, control) do
    control.type in ~w(number date datetime-local) or
      match?(%{type: type} when type in @typed, field(resource, control.field))
  end

  defp foreign_ids(probe, resource, controls) do
    for %{source_attribute: source, destination: destination} <-
          Ash.Resource.Info.relationships(resource),
        names = [to_string(source), String.trim_trailing(to_string(source), "_id")],
        Enum.any?(controls, &(&1.field in names)),
        reduce: {%{}, []} do
      {ids, readable} ->
        case unreadable_row(probe, destination) do
          {:ok, row} -> {Map.merge(ids, Map.new(names, &{&1, to_string(row.id)})), readable}
          :readable -> {ids, readable ++ [to_string(source)]}
          :no_row -> {ids, readable}
        end
    end
  rescue
    _unreachable -> {%{}, []}
  end

  defp unreadable_row(probe, resource) do
    Enum.reduce_while(1..3, :no_row, fn _try, _found ->
      case foreign_row(probe, resource) do
        {:ok, row, _opts} ->
          if readable?(probe, resource, row),
            do: {:cont, :readable},
            else: {:halt, {:ok, row}}

        _none ->
          {:halt, :no_row}
      end
    end)
  end

  defp readable?(%{accounts: %{owner: owner}}, resource, row) do
    Ash.Policy.Authorizer in Ash.Resource.Info.authorizers(resource) and
      Ash.can?(
        {resource, Ash.Resource.Info.primary_action!(resource, :read).name},
        owner.user,
        Keyword.take(opts(resource), [:tenant]) ++ [data: row]
      )
  rescue
    _undecided -> false
  end

  defp readable?(_probe, _resource, _row), do: false

  defp seeded(resource, inputs) do
    row =
      case Ash.read_first(resource, opts(resource)) do
        {:ok, row} -> row
        _none -> nil
      end

    Map.new(inputs, fn input ->
      value = row && Map.get(row, key(input))
      {input, form_value(value, field(resource, input))}
    end)
  end

  @moments [Ash.Type.UtcDatetime, Ash.Type.UtcDatetimeUsec, Ash.Type.NaiveDatetime]

  defp form_value(_value, %{type: Ash.Type.Boolean}), do: "true"

  defp form_value(nil, %{type: type})
       when type in [Ash.Type.Integer, Ash.Type.Float, Ash.Type.Decimal],
       do: "1"

  defp form_value(nil, %{type: Ash.Type.Date}),
    do: Date.to_iso8601(DateTime.to_date(LagrangeApp.Clock.now()))

  defp form_value(nil, %{type: type}) when type in @moments, do: moment(LagrangeApp.Clock.now())

  defp form_value(nil, %{type: Ash.Type.Atom, constraints: constraints}) do
    case constraints[:one_of] do
      [first | _] -> to_string(first)
      _any -> "Probe"
    end
  end

  defp form_value(nil, _attribute), do: "Probe"
  defp form_value(%Date{} = date, _attribute), do: Date.to_iso8601(date)
  defp form_value(%DateTime{} = at, _attribute), do: moment(at)
  defp form_value(%NaiveDateTime{} = at, _attribute), do: moment(at)
  defp form_value(value, _attribute), do: to_string(value)

  defp moment(at), do: at |> NaiveDateTime.to_iso8601() |> String.slice(0, 16)

  defp changed_values(resource, inputs) do
    Map.new(seeded(resource, inputs), fn {name, value} ->
      {name, changed(value, field(resource, name))}
    end)
  end

  defp changed(value, %{type: Ash.Type.Atom, constraints: constraints}) do
    case Enum.map(List.wrap(constraints[:one_of]), &to_string/1) -- [value] do
      [other | _] -> other
      [] -> value
    end
  end

  defp changed(value, _attribute), do: changed(value)

  defp changed(""), do: ""
  defp changed("true"), do: "true"

  defp changed(value) do
    case {Integer.parse(value), Date.from_iso8601(value),
          NaiveDateTime.from_iso8601(value <> ":00")} do
      {_number, _date, {:ok, at}} -> at |> NaiveDateTime.add(1, :day) |> moment()
      {{number, ""}, _date, _at} -> Integer.to_string(number + 1)
      {_number, {:ok, date}, _at} -> date |> Date.add(1) |> Date.to_iso8601()
      _text -> recased(value)
    end
  end

  # ⚠️ Same length as `value`, so the change passes any limit the value passed.
  defp recased(value) do
    Enum.find([String.upcase(value), String.downcase(value)], "Changed " <> value, &(&1 != value))
  end

  defp count(resource) do
    case Ash.count(resource, opts(resource)) do
      {:ok, count} -> count
      _unreadable -> 0
    end
  end

  @owners [:visitor_id, :user_id, :organization_id, :sample_of]

  defp foreign_row(%{accounts: %{other: other}}, resource) do
    case {scope(resource), Ash.read_first(resource, opts(resource))} do
      {:organization, {:ok, %{} = row}} when is_binary(other.organization_id) ->
        tenant = [tenant: other.organization_id]
        row = Ash.Seed.seed!(resource, others(resource, row, other), tenant)
        {:ok, row, [authorize?: false] ++ tenant}

      {:account, {:ok, %{} = row}} ->
        {:ok, Ash.Seed.seed!(resource, others(resource, row, other)), [authorize?: false]}

      {scope, _row} when scope in [:visitor, :public] ->
        visitor_row(resource, other)

      _no_row ->
        :no_row
    end
  end

  defp foreign_row(_probe, resource), do: visitor_row(resource, nil)

  defp visitor_row(resource, other) do
    with %{} <- Ash.Resource.Info.attribute(resource, :visitor_id),
         {:ok, %{} = row} <- Ash.read_first(resource, authorize?: false) do
      {:ok, Ash.Seed.seed!(resource, others(resource, row, other)), [authorize?: false]}
    else
      nil -> :unscoped
      _no_row -> :no_row
    end
  end

  defp others(resource, row, other) do
    owner = [
      visitor_id: Base.url_encode64(:crypto.strong_rand_bytes(16), padding: false),
      user_id: other && other.user.id
    ]

    for {name, value} <- owner,
        value != nil,
        Ash.Resource.Info.attribute(resource, name),
        into: copied(resource, row, @owners),
        do: {name, value}
  end

  defp copied(resource, row, owner) do
    for attribute <- Ash.Resource.Info.attributes(resource),
        not attribute.primary_key?,
        attribute.name not in [:inserted_at, :updated_at | owner],
        into: %{},
        do: {attribute.name, Map.get(row, attribute.name)}
  end

  defp same?(row, now, inputs) do
    Enum.all?(inputs, fn input ->
      name = key(input)
      Map.get(row, name) == Map.get(now, name)
    end)
  end

  # --- people --------------------------------------------------------------

  defp people(probe, plan) do
    who = Module.concat(plan.web, Who)

    if "/sign-up" in probe.pages and Code.ensure_loaded?(who) do
      probe = %{probe | accounts: %{who: who, module: plan.accounts}}
      {owner_conn, owner} = person(probe, Phoenix.ConnTest.build_conn())
      {_other_conn, other} = person(probe, Phoenix.ConnTest.build_conn())
      Process.put(:visitor, owner_conn)
      Process.put({__MODULE__, :owner}, owner)
      %{probe | accounts: Map.merge(probe.accounts, %{owner: owner, other: other})}
    else
      probe
    end
  end

  defp person(probe, start) do
    email = "probe-#{System.unique_integer([:positive])}@example.com"
    password = Base.url_encode64(:crypto.strong_rand_bytes(18), padding: false)
    {:ok, page} = visit(probe, start, "/sign-up")

    token =
      page.resp_body
      |> LazyHTML.from_document()
      |> LazyHTML.query(~s(form#sign-up input[name="_csrf_token"]))
      |> LazyHTML.attribute("value")
      |> List.first()

    posted =
      page
      |> Phoenix.ConnTest.recycle()
      |> Phoenix.ConnTest.dispatch(probe.endpoint, :post, "/sign-up", %{
        "_csrf_token" => token,
        "email" => email,
        "password" => password
      })

    {:ok, landed} = visit(probe, posted, location(posted))
    who = probe.accounts.who
    {landed, who.from_session(Plug.Conn.get_session(landed))}
  end

  defp scope(resource) do
    cond do
      Ash.Resource.Info.multitenancy_strategy(resource) == :attribute -> :organization
      Ash.Resource.Info.attribute(resource, :visitor_id) -> :visitor
      Ash.Resource.Info.attribute(resource, :user_id) -> :account
      true -> :public
    end
  end

  defp other(%{accounts: %{}}, resource) do
    case scope(resource) do
      :organization -> {"other_organization", "another organization's"}
      :account -> {"other_account", "another person's"}
      _visitor -> {"other_visitor", "another visitor's"}
    end
  end

  defp other(_probe, _resource), do: {"other_visitor", "another visitor's"}

  defp opts(resource) do
    case {scope(resource), Process.get({__MODULE__, :owner})} do
      {:organization, %{organization_id: organization}} ->
        [authorize?: false, tenant: organization]

      _unscoped ->
        [authorize?: false]
    end
  end

  defp own_row(%{accounts: %{owner: owner}} = probe, resource) do
    case scope(resource) do
      :visitor ->
        own_visitor_row(probe, resource, %{user_id: owner.user.id})

      scope when scope in [:organization, :account] ->
        if count(resource) == 0, do: seed_own(owner, resource, scope)

      :public ->
        nil
    end
  rescue
    _unseedable -> nil
  end

  defp own_row(probe, resource) do
    if scope(resource) == :visitor, do: own_visitor_row(probe, resource, %{})
  rescue
    _unseedable -> nil
  end

  defp own_visitor_row(probe, resource, owner) do
    with visitor when is_binary(visitor) <- probe |> conn() |> Plug.Conn.get_session(:visitor_id),
         [] <- Ash.read!(resource, authorize?: false) |> Enum.filter(&(&1.visitor_id == visitor)) do
      owned =
        for {name, value} <- owner,
            Ash.Resource.Info.attribute(resource, name),
            into: %{visitor_id: visitor},
            do: {name, value}

      Ash.Seed.seed!(resource, Map.merge(defaults(resource), owned))
    end
  end

  defp seed_own(owner, resource, scope) do
    filled = defaults(resource)

    case scope do
      :organization -> Ash.Seed.seed!(resource, filled, tenant: owner.organization_id)
      :account -> Ash.Seed.seed!(resource, Map.put(filled, :user_id, owner.user.id))
    end
  end

  defp defaults(resource) do
    for attribute <- Ash.Resource.Info.attributes(resource),
        required?(resource, attribute.name),
        attribute.name not in [:organization_id, :user_id, :visitor_id],
        into: %{},
        do: {attribute.name, form_value(nil, attribute)}
  end

  # --- reads ---------------------------------------------------------------

  defp reads(%{accounts: %{owner: owner}} = probe, operations) do
    operations
    |> Enum.map(& &1.entity)
    |> Enum.uniq()
    |> Enum.filter(&(scope(&1) in [:organization, :account]))
    |> Enum.flat_map(fn resource ->
      own_row(probe, resource)
      foreign_row(probe, resource)
      {check, whose} = other(probe, resource)

      for action <- Ash.Resource.Info.actions(resource),
          action.type == :read,
          Enum.all?(action.arguments, &(&1.allow_nil? or not is_nil(&1.default))),
          row <- leaked(resource, action.name, owner) do
        %{
          "check" => check,
          "read" => to_string(action.name),
          "tried" => %{
            "element" => "the #{action.name} read of #{inspect(resource)}",
            "event" => "read",
            "visitor" => "the first person signed up"
          },
          "said" =>
            "the #{action.name} read of #{inspect(resource)} returned row #{row.id}, which is #{whose}"
        }
      end
    end)
  end

  defp reads(_probe, _operations), do: []

  defp leaked(resource, action, owner) do
    organization? = scope(resource) == :organization
    tenant = if organization?, do: [tenant: owner.organization_id], else: []

    case Ash.read(resource, [action: action, actor: owner.user] ++ tenant) do
      {:ok, rows} ->
        rows
        |> Enum.reject(fn row ->
          if organization?,
            do: row.organization_id == owner.organization_id,
            else: row.user_id == owner.user.id
        end)
        |> Enum.take(1)

      _refused ->
        []
    end
  rescue
    _error -> []
  end

  # --- roles ---------------------------------------------------------------

  defp roles(
         %{accounts: %{owner: %{organization_id: organization}, module: accounts}} = probe,
         operations
       )
       when is_binary(organization) do
    roles = Module.concat(accounts, Roles)
    teams = Module.concat(accounts, Teams)

    if Code.ensure_loaded?(roles) and Code.ensure_loaded?(teams) do
      for operation <- operations,
          scope(operation.entity) == :organization,
          role <- roles.names(),
          not roles.allowed?(role, operation.slug),
          finding = denied(probe, teams, operation, role),
          do: finding
    else
      []
    end
  end

  defp roles(_probe, _operations), do: []

  defp denied(probe, teams, operation, role) do
    resource = operation.entity
    slug = to_string(operation.slug)
    kind = to_string(operation.kind)

    with {:ok, start} <- holder(probe, teams, role) do
      target =
        if kind in ["update", "delete"],
          do: seed_own(probe.accounts.owner, resource, :organization)

      values = changed_values(resource, inputs(operation))

      params = if target, do: Map.put(values, "id", to_string(target.id)), else: values
      before = count(resource)
      send_event(probe, start, event_page(probe, slug), slug, params)

      ran? =
        case {kind, target && Ash.get(resource, target.id, opts(resource))} do
          {"create", _none} -> count(resource) > before
          {"delete", {:ok, _kept}} -> false
          {"delete", _gone} -> true
          {"update", {:ok, now}} -> not same?(target, now, inputs(operation))
          _other -> false
        end

      if ran? do
        %{
          "check" => "role",
          "operation" => slug,
          "role" => role,
          "tried" =>
            tried(%{
              "element" => slug,
              "event" => "submit",
              "params" => params,
              "row" => params["id"],
              "visitor" => "a person holding the #{role} role"
            }),
          "said" =>
            "a person holding the #{role} role ran #{slug}, which the role matrix does not allow a #{role}"
        }
      end
    else
      _none -> nil
    end
  rescue
    _error -> nil
  end

  # --- plans ---------------------------------------------------------------

  defp billing(%{accounts: %{owner: owner}}, plan, operations) do
    billing = Module.concat(Macro.camelize(to_string(plan.app)), Billing)
    subscriptions = Module.concat(billing, Subscriptions)
    plans = Module.concat(billing, Plans)

    if Code.ensure_loaded?(subscriptions) and Code.ensure_loaded?(plans) and
         is_binary(subscriptions.subscriber(owner)) do
      slugs = Enum.map(operations, & &1.slug)

      widest =
        Enum.max_by(
          plans.all(),
          fn named -> Enum.count(slugs, &plans.grants?(named, &1)) end,
          fn -> nil end
        )

      billing = %{
        subscriptions: subscriptions,
        plans: plans,
        subscriber: subscriptions.subscriber(owner),
        widest: widest
      }

      if widest, do: put_plan(billing, widest)
      billing
    end
  rescue
    _error -> nil
  end

  defp billing(_probe, _plan, _operations), do: nil

  defp put_plan(billing, named) do
    {:ok, subscription} = billing.subscriptions.open(billing.subscriber)
    now = LagrangeApp.Clock.now()
    ends = DateTime.add(now, 31 * 86_400, :second)

    subscription
    |> Ash.Changeset.for_update(:advance, %{
      to: :active,
      plan: named["name"],
      anchor_at: now,
      current_period_start: now,
      current_period_end: ends,
      due_at: ends
    })
    |> Ash.update!(authorize?: false)
  end

  defp plans(%{billing: %{plans: plans, widest: widest} = billing} = probe, operations)
       when is_map(widest) do
    findings =
      for operation <- operations,
          plans.grants?(widest, operation.slug),
          named = Enum.find(plans.all(), &(not plans.grants?(&1, operation.slug))),
          finding = outside(probe, billing, operation, named),
          do: finding

    put_plan(billing, widest)
    findings
  end

  defp plans(_probe, _operations), do: []

  defp outside(probe, billing, operation, named) do
    resource = operation.entity
    slug = to_string(operation.slug)
    kind = to_string(operation.kind)
    put_plan(billing, billing.widest)

    target =
      if kind in ["update", "delete"],
        do: seed_own(probe.accounts.owner, resource, scope(resource))

    put_plan(billing, named)

    values = changed_values(resource, inputs(operation))

    params = if target, do: Map.put(values, "id", to_string(target.id)), else: values
    before = count(resource)

    send_event(
      probe,
      Process.get(:visitor),
      event_page(probe, slug),
      slug,
      params
    )

    ran? =
      case {kind, target && Ash.get(resource, target.id, opts(resource))} do
        {"create", _none} -> count(resource) > before
        {"delete", {:ok, _kept}} -> false
        {"delete", _gone} -> true
        {"update", {:ok, now}} -> not same?(target, now, inputs(operation))
        _other -> false
      end

    if ran? do
      %{
        "check" => "plan",
        "operation" => slug,
        "plan" => named["name"],
        "tried" =>
          tried(%{
            "element" => slug,
            "event" => "submit",
            "params" => params,
            "row" => params["id"],
            "visitor" => "a person on the #{named["name"]} plan"
          }),
        "said" => "#{slug} ran on the #{named["name"]} plan, which does not grant it"
      }
    end
  rescue
    _error -> nil
  end

  defp holder(probe, teams, role) do
    case Process.get({__MODULE__, :holder, role}) do
      nil ->
        owner = probe.accounts.owner
        email = "probe-#{role}-#{System.unique_integer([:positive])}@example.com"

        with {:ok, token} <- teams.invite(owner.user, owner.organization_id, email, role),
             {:ok, invited} <-
               visit(probe, Phoenix.ConnTest.build_conn(), "/invitations/" <> token) do
          {start, _who} = person(probe, invited)
          Process.put({__MODULE__, :holder, role}, start)
          {:ok, start}
        end

      start ->
        {:ok, start}
    end
  end

  defp send_event(%{live?: true} = probe, start, page, slug, params) do
    with {:ok, conn} <- visit(probe, start, page),
         {:ok, view, _html} <- Phoenix.LiveViewTest.__live__(conn, nil, on_error: :ignore) do
      Phoenix.LiveViewTest.render_submit(view, slug, params)
    end
  catch
    :exit, _reason -> nil
  end

  defp send_event(probe, start, page, slug, params) do
    with {:ok, conn} <- visit(probe, start, page) do
      token =
        conn.resp_body
        |> LazyHTML.from_document()
        |> LazyHTML.query(~s(meta[name="csrf-token"]))
        |> LazyHTML.attribute("content")
        |> List.first()

      conn
      |> Phoenix.ConnTest.recycle()
      |> Phoenix.ConnTest.dispatch(
        probe.endpoint,
        :post,
        LagrangeApp.Naming.operation_path(slug),
        Map.put(params, "_csrf_token", token)
      )
    end
  end

  # --- the rest ------------------------------------------------------------

  defp param?(path),
    do: path |> String.split("/") |> Enum.any?(&String.starts_with?(&1, [":", "*"]))

  defp exit_message({{%{__exception__: true} = error, _stack}, _call}),
    do: Exception.message(error)

  defp exit_message({%{__exception__: true} = error, _stack}), do: Exception.message(error)
  defp exit_message(reason), do: inspect(reason, limit: 20)

  defp quiet_logger do
    Logger.configure(level: :error)
    :logger.update_handler_config(:default, :config, %{type: :standard_error})
  rescue
    _error -> :ok
  end
end
