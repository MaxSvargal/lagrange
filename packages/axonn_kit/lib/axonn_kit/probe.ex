defmodule AxonnKit.Probe do
  @moduledoc """
  Drives an application as a visitor would, through its endpoint and never a
  socket (`agents/FR-315`). Every operation `<App>Web.Operations.operations/0`
  lists is submitted filled from a seeded row, with each required input blank,
  and, for an update or a delete, aimed at another visitor's row; every page
  the router serves is looked for by following links from `/`. Prints one
  JSON object per finding and a last
  `{"probed": slugs, "required": %{slug => inputs}, "pages": paths}` line.
  Every write runs in a sandboxed transaction that is rolled back.
  """

  @compile {:no_warn_undefined,
            [
              Ecto.Adapters.SQL.Sandbox,
              LazyHTML,
              Phoenix.ConnTest,
              Phoenix.LiveViewTest,
              Phoenix.Router,
              Plug.Conn
            ]}

  @doc "The shell command that probes the application from its root."
  def command, do: ~s{mix run --no-start -e "AxonnKit.Probe.main()"}

  @doc "Starts the application, probes it and prints the findings."
  def main do
    plan = plan()
    start(plan)
    ExUnit.start(autorun: false, formatters: [])
    :persistent_term.put({__MODULE__, :plan}, plan)

    Code.eval_quoted(
      quote do
        defmodule AxonnKit.ProbeTest do
          use ExUnit.Case

          @tag timeout: :infinity
          test "probe" do
            AxonnKit.Probe.report(:persistent_term.get({AxonnKit.Probe, :plan}))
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
    names = AxonnKit.Naming.names(to_string(app))
    repo = if Code.ensure_loaded?(names.repo), do: names.repo
    %{app: app, web: names.web, endpoint: Module.concat(names.web, Endpoint), repo: repo}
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

    {pages, live?} = pages(Module.concat(plan.web, Router))
    operations = operations(plan.web)
    probe = %{endpoint: plan.endpoint, live?: live?, pages: pages}
    findings = navigation(probe) ++ Enum.flat_map(operations, &operation(probe, &1))

    Enum.each(findings, &IO.puts(JSON.encode!(&1)))

    IO.puts(
      JSON.encode!(%{
        "probed" => Enum.map(operations, &to_string(&1.slug)),
        "required" => Map.new(operations, &{to_string(&1.slug), required(&1.entity, inputs(&1))}),
        "pages" => pages
      })
    )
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

    pages =
      for %{path: path} <- routes,
          not param?(path),
          not String.starts_with?(path, ["/dev", "/live", "/assets", "/phoenix"]),
          uniq: true,
          do: path

    {pages, Enum.any?(routes, &(&1.plug == Phoenix.LiveView.Plug))}
  end

  @doc "Whether `name` must be given: not nil, no default, not generated."
  def required?(resource, name) do
    case Ash.Resource.Info.attribute(resource, name) do
      %{allow_nil?: false, default: nil, generated?: false, primary_key?: false} -> true
      _optional -> false
    end
  end

  defp required(resource, inputs),
    do: Enum.filter(inputs, &required?(resource, String.to_atom(&1)))

  # --- navigation ----------------------------------------------------------

  defp navigation(probe) do
    {reached, links} = walk(probe, ["/"], MapSet.new(), %{})

    for path <- probe.pages, not MapSet.member?(reached, path) do
      missed_by = for {from, hrefs} <- links, path not in hrefs, do: from
      %{"check" => "navigation", "page" => path, "missed_by" => Enum.sort(missed_by)}
    end
  end

  defp walk(_probe, [], reached, links), do: {reached, links}

  defp walk(probe, [path | queue], reached, links) do
    if MapSet.member?(reached, path) do
      walk(probe, queue, reached, links)
    else
      reached = MapSet.put(reached, path)

      hrefs =
        case visit(probe, conn(probe), path) do
          {:ok, conn} -> hrefs(conn.resp_body)
          _unreachable -> []
        end

      walk(probe, queue ++ hrefs, reached, Map.put(links, path, hrefs))
    end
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

  defp operation(probe, operation) do
    slug = to_string(operation.slug)
    kind = to_string(operation.kind)
    resource = operation.entity
    inputs = inputs(operation)
    op = %{"slug" => slug, "kind" => kind, "inputs" => inputs}
    selector = selector(probe, slug)

    case form_page(probe, selector) do
      nil ->
        [
          %{
            "check" => "form",
            "operation" => slug,
            "said" => "no page of #{inspect(probe.pages)} has its form"
          }
        ]

      page ->
        seeded = seeded(resource, inputs)
        filled = filled(probe, op, resource, page, selector, seeded)

        blanks =
          for input <- required(resource, inputs),
              finding =
                blank(probe, op, resource, page, selector, Map.put(seeded, input, ""), input),
              do: finding

        others =
          if kind in ["update", "delete"],
            do: List.wrap(other_visitor(probe, op, resource, page, selector, seeded)),
            else: []

        List.wrap(filled) ++ blanks ++ others
    end
  end

  defp filled(probe, op, resource, page, selector, values) do
    before = count(resource)
    outcome = submit(probe, page, selector, values, %{})
    after_count = count(resource)
    base = %{"check" => "submit", "operation" => op["slug"], "page" => page, "values" => values}

    case outcome do
      {:raised, said} ->
        Map.merge(base, %{"response" => "server error", "said" => said})

      {_where, html} ->
        refusal = refusal(html)

        cond do
          refusal != "" ->
            Map.merge(base, %{"response" => "refused", "said" => refusal})

          op["kind"] == "create" and after_count <= before ->
            Map.merge(base, %{"response" => "refused", "said" => "nothing was saved"})

          op["kind"] == "create" and not shown?(html, values) ->
            Map.merge(base, %{
              "response" => "saved, not shown",
              "said" => "the page it returned to shows none of #{inspect(Map.values(values))}"
            })

          true ->
            nil
        end
    end
  end

  defp blank(probe, op, resource, page, selector, values, input) do
    before = count(resource)
    outcome = submit(probe, page, selector, values, %{})
    after_count = count(resource)

    base = %{
      "check" => "blank",
      "operation" => op["slug"],
      "input" => input,
      "page" => page,
      "values" => values
    }

    case outcome do
      {:raised, said} ->
        Map.merge(base, %{"response" => "server error", "said" => said})

      {{:left, to}, _html} ->
        Map.merge(base, %{
          "response" => "left the page",
          "said" => "the visitor was sent to #{to}"
        })

      {:stayed, html} ->
        cond do
          op["kind"] == "create" and after_count > before ->
            Map.merge(base, %{
              "response" => "saved",
              "said" => "a row was saved with #{input} blank"
            })

          refusal(html) == "" ->
            Map.merge(base, %{"response" => "silent", "said" => "the page shows no refusal"})

          true ->
            nil
        end
    end
  end

  defp other_visitor(probe, op, resource, page, selector, values) do
    base = %{"check" => "other_visitor", "operation" => op["slug"], "page" => page}

    case foreign_row(resource) do
      {:ok, row} ->
        changed = Map.new(values, fn {name, value} -> {name, changed(value)} end)
        outcome = submit(probe, page, selector, changed, %{"id" => to_string(row.id)})
        now = Ash.get(resource, row.id, authorize?: false)

        untouched? =
          case {op["kind"], now} do
            {"delete", {:ok, _still_there}} -> true
            {"delete", _gone} -> false
            {"update", {:ok, now}} -> same?(row, now, op["inputs"])
            {"update", _gone} -> false
          end

        case outcome do
          {:raised, said} ->
            Map.merge(base, %{"values" => changed, "response" => "server error", "said" => said})

          _answered when untouched? ->
            nil

          _answered ->
            Map.merge(base, %{
              "values" => changed,
              "response" => "changed",
              "said" => "another visitor's #{inspect(resource)} #{row.id} was #{op["kind"]}d"
            })
        end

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

  # --- submitting ----------------------------------------------------------

  defp submit(%{live?: true} = probe, page, selector, values, extra) do
    with {:ok, conn} <- visit(probe, conn(probe), page),
         {:ok, view, _html} <- Phoenix.LiveViewTest.__live__(conn, nil, []) do
      result =
        view
        |> Phoenix.LiveViewTest.form(selector, values)
        |> Phoenix.LiveViewTest.render_submit(extra)

      case result do
        html when is_binary(html) ->
          {:stayed, html}

        {:error, {kind, %{to: to}}} when kind in [:live_redirect, :redirect] ->
          followed(probe, conn, page, to)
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

  defp submit(probe, page, selector, values, extra) do
    with {:ok, conn} <- visit(probe, conn(probe), page) do
      form = conn.resp_body |> LazyHTML.from_document() |> LazyHTML.query(selector)
      [action] = form |> LazyHTML.attribute("action") |> Enum.take(1)

      hidden =
        form
        |> LazyHTML.query("input[type=hidden]")
        |> Enum.map(&{attribute(&1, "name"), attribute(&1, "value")})
        |> Map.new()

      params = hidden |> Map.merge(values) |> Map.merge(extra)

      posted =
        conn
        |> Phoenix.ConnTest.recycle()
        |> Phoenix.ConnTest.dispatch(probe.endpoint, :post, action, params)

      cond do
        posted.status >= 500 -> {:raised, "#{action} answered #{posted.status}"}
        posted.status in 300..399 -> followed(probe, posted, page, location(posted))
        true -> {:stayed, posted.resp_body}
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
        where = if URI.parse(to).path == page, do: :stayed, else: {:left, to}
        {where, landed.resp_body}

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

  defp form_page(probe, selector) do
    Enum.find_value(probe.pages, fn path ->
      with {:ok, conn} <- visit(probe, conn(probe), path),
           found when found != [] <-
             conn.resp_body
             |> LazyHTML.from_document()
             |> LazyHTML.query(selector)
             |> Enum.to_list() do
        path
      else
        _absent -> nil
      end
    end)
  end

  defp selector(%{live?: true}, slug), do: ~s(form[phx-submit="#{slug}"])
  defp selector(_probe, slug), do: ~s(form[action="#{AxonnKit.Naming.operation_path(slug)}"])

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

  defp seeded(resource, inputs) do
    row =
      case Ash.read_first(resource, authorize?: false) do
        {:ok, row} -> row
        _none -> nil
      end

    Map.new(inputs, fn input ->
      value = row && Map.get(row, String.to_atom(input))
      {input, form_value(value, attribute_type(resource, input))}
    end)
  end

  defp form_value(_value, Ash.Type.Boolean), do: "true"

  defp form_value(nil, type) when type in [Ash.Type.Integer, Ash.Type.Float, Ash.Type.Decimal],
    do: "1"

  defp form_value(nil, Ash.Type.Date), do: Date.to_iso8601(Date.utc_today())
  defp form_value(nil, _type), do: "Probe"
  defp form_value(%Date{} = date, _type), do: Date.to_iso8601(date)
  defp form_value(value, _type), do: to_string(value)

  defp changed(""), do: ""
  defp changed(value), do: "Changed " <> value

  defp attribute_type(resource, input) do
    case Ash.Resource.Info.attribute(resource, String.to_atom(input)) do
      %{type: type} -> type
      nil -> nil
    end
  end

  defp count(resource) do
    case Ash.count(resource, authorize?: false) do
      {:ok, count} -> count
      _unreadable -> 0
    end
  end

  defp foreign_row(resource) do
    with %{} <- Ash.Resource.Info.attribute(resource, :visitor_id),
         {:ok, %{} = row} <- Ash.read_first(resource, authorize?: false) do
      attributes =
        for attribute <- Ash.Resource.Info.attributes(resource),
            not attribute.primary_key?,
            attribute.name not in [:visitor_id, :inserted_at, :updated_at],
            into: %{},
            do: {attribute.name, Map.get(row, attribute.name)}

      other = Base.url_encode64(:crypto.strong_rand_bytes(16), padding: false)
      {:ok, Ash.Seed.seed!(resource, Map.put(attributes, :visitor_id, other))}
    else
      nil -> :unscoped
      _no_row -> :no_row
    end
  end

  defp same?(row, now, inputs) do
    Enum.all?(inputs, fn input ->
      name = String.to_atom(input)
      Map.get(row, name) == Map.get(now, name)
    end)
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
