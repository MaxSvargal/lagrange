defmodule AxonnKit.OperationTest do
  @moduledoc """
  The test an operation is generated with: submitted filled it saves, with
  each required input blank it is refused on the page and saves nothing, and
  another visitor's row is beyond its reach.
  """

  @doc "The test of `operation` in the application `names` (`web`, `domain`, `repo`) names."
  def source(names, base, operation) do
    [header(), tests(operation), helpers(base, operation)]
    |> Enum.join("\n")
    |> String.replace("__WEB__", inspect(names.web))
    |> String.replace("__CAMEL__", AxonnKit.camelize(operation.slug))
    |> String.replace("__RESOURCE__", inspect(operation.resource))
    |> String.replace("__DOMAIN__", inspect(names.domain))
    |> String.replace("__REPO__", inspect(names.repo))
    |> String.replace("__ACTION__", AxonnKit.Naming.operation_path(operation.slug))
    |> String.replace("__INPUTS__", inspect(operation.inputs))
    |> String.replace("__PAGESLUG__", AxonnKit.Naming.page_slug(operation.page))
    |> String.replace("__PAGE__", operation.page)
    |> String.replace("__TABLE__", operation.table)
    |> String.replace("__SLUG__", operation.slug)
    |> Code.format_string!()
    |> IO.iodata_to_binary()
    |> Kernel.<>("\n")
  end

  defp header do
    ~S'''
    defmodule __WEB__.Operations.__CAMEL__Test do
      use ExUnit.Case, async: false

      import PhoenixTest

      alias __RESOURCE__, as: Entity
      alias __WEB__.Samples

      @inputs __INPUTS__
      @page "__PAGE__"

      setup do
        :ok = Ecto.Adapters.SQL.Sandbox.checkout(__REPO__)
        Ecto.Adapters.SQL.Sandbox.mode(__REPO__, {:shared, self()})
      end
    '''
  end

  defp tests(%{kind: :create}) do
    ~S'''
      test "submitted with every input filled, it saves a row for the visitor" do
        session = visit(Phoenix.ConnTest.build_conn(), @page)

        session
        |> within("#__SLUG__", &(&1 |> fill(filled()) |> submit_form()))
        |> refute_has("[data-generated=errors]")

        {:ok, rows} = __DOMAIN__.list___TABLE___for_visitor(visitor(session))
        assert Enum.any?(rows, &(&1.visitor_id == visitor(session) and has?(&1, filled())))
      end

      test "submitted with each required input blank, it is refused on the page and saves nothing" do
        for input <- @inputs, Samples.required?(Entity, String.to_existing_atom(input)) do
          before = Ash.count!(Entity)

          visit(Phoenix.ConnTest.build_conn(), @page)
          |> within("#__SLUG__", &(&1 |> fill(Map.put(filled(), input, "")) |> submit_form()))
          |> assert_path(@page)
          |> assert_has("[data-generated=errors]")

          assert Ash.count!(Entity) == before, "a blank #{input} was saved"
        end
      end

      test "a row one visitor saves is not shown to another visitor" do
        session = visit(Phoenix.ConnTest.build_conn(), @page)
        within(session, "#__SLUG__", &(&1 |> fill(filled()) |> submit_form()))

        other = visit(Phoenix.ConnTest.build_conn(), @page)
        {:ok, rows} = __DOMAIN__.list___TABLE___for_visitor(visitor(other))

        refute Enum.any?(rows, &(&1.visitor_id == visitor(session)))
      end
    '''
  end

  defp tests(%{kind: :update}) do
    ~S'''
      test "submitted with every input filled, it changes the visitor's row" do
        {session, own} = with_own_row()

        session
        |> within("#__SLUG__-#{own.id}", &(&1 |> fill(changed()) |> submit_form()))
        |> refute_has("[data-generated=errors]")

        assert has?(Ash.get!(Entity, own.id), changed())
      end

      test "submitted with each required input blank, it is refused on the page and changes nothing" do
        for input <- @inputs, Samples.required?(Entity, String.to_existing_atom(input)) do
          {session, own} = with_own_row()

          session
          |> within("#__SLUG__-#{own.id}", &(&1 |> fill(Map.put(changed(), input, "")) |> submit_form()))
          |> assert_path(@page)
          |> assert_has("[data-generated=errors]")

          assert Ash.get!(Entity, own.id) |> Map.take(fields()) == Map.take(own, fields()),
                 "a blank #{input} changed the row"
        end
      end

      test "aimed at another visitor's row, it changes nothing" do
        {session, own} = with_own_row()
        theirs = Samples.seed!(Entity, %{visitor_id: "another-visitor"})

        forge(session, own, Map.put(changed(), "id", theirs.id))

        assert Ash.get!(Entity, theirs.id) |> Map.take(fields()) == Map.take(theirs, fields())
      end
    '''
  end

  defp tests(%{kind: :delete}) do
    ~S'''
      test "submitted, it removes the visitor's row" do
        {session, own} = with_own_row()

        within(session, "#__SLUG__-#{own.id}", &submit_form/1)

        assert {:error, _gone} = Ash.get(Entity, own.id)
      end

      test "aimed at another visitor's row, it removes nothing" do
        {session, own} = with_own_row()
        theirs = Samples.seed!(Entity, %{visitor_id: "another-visitor"})

        forge(session, own, %{"id" => theirs.id})

        assert {:ok, _kept} = Ash.get(Entity, theirs.id)
      end
    '''
  end

  defp helpers(base, %{kind: kind}) do
    [
      visitor(),
      if(kind == :create, do: filled(), else: ""),
      if(kind in [:create, :update], do: entering(), else: ""),
      if(kind == :update, do: changing(), else: ""),
      if(kind in [:update, :delete], do: own_row() <> forge(base), else: ""),
      "end\n"
    ]
    |> Enum.join()
  end

  defp visitor do
    ~S'''

      defp visitor(session), do: Plug.Conn.get_session(session.conn, :visitor_id)

      defp submit_form(session), do: click_button(session, "button", "")
    '''
  end

  defp filled do
    ~S'''

      defp filled, do: Map.new(@inputs, &{&1, Samples.form_value(Entity, String.to_existing_atom(&1))})
    '''
  end

  defp entering do
    ~S'''

      defp fill(session, values) do
        Enum.reduce(values, session, fn {input, value}, session ->
          fill_in(session, input |> String.replace("_", " ") |> String.capitalize(), with: value)
        end)
      end

      defp has?(row, values) do
        Enum.all?(values, fn {input, value} ->
          to_string(Map.get(row, String.to_existing_atom(input))) == value
        end)
      end
    '''
  end

  defp changing do
    ~S'''

      defp fields, do: Enum.map(@inputs, &String.to_existing_atom/1) ++ [:visitor_id]

      defp changed do
        Map.new(@inputs, fn input ->
          case Samples.form_value(Entity, String.to_existing_atom(input)) do
            "Sample" -> {input, "Changed #{input}"}
            value -> {input, value}
          end
        end)
      end
    '''
  end

  defp own_row do
    ~S'''

      defp with_own_row do
        session = visit(Phoenix.ConnTest.build_conn(), @page)
        own = Samples.seed!(Entity, %{visitor_id: visitor(session)})
        {visit(session, @page), own}
      end
    '''
  end

  defp forge(:app) do
    ~S'''

      defp forge(session, own, params) do
        unwrap(session, fn view ->
          view
          |> Phoenix.LiveViewTest.form("#__SLUG__-#{own.id}")
          |> Phoenix.LiveViewTest.render_submit(params)
        end)
      end
    '''
  end

  defp forge(:site) do
    ~S'''

      defp forge(session, _own, params) do
        session.conn
        |> Phoenix.ConnTest.recycle()
        |> Plug.Conn.put_private(:plug_skip_csrf_protection, true)
        |> Phoenix.ConnTest.dispatch(__WEB__.Endpoint, :post, "__ACTION__", Map.put(params, "_page", "__PAGESLUG__"))
      end
    '''
  end
end
