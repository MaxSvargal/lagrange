defmodule LagrangeGen.ViewsTest do
  use ExUnit.Case, async: true

  alias LagrangeGen.Plan

  @task %{
    "name" => "Task",
    "fields" => [
      %{"name" => "title", "type" => "string"},
      %{"name" => "done", "type" => "boolean"},
      %{"name" => "stage", "type" => "choice", "values" => ["new", "won"]}
    ],
    "views" => [
      %{"name" => "All"},
      %{"name" => "Open", "field" => "done", "value" => false},
      %{"name" => "Done", "field" => "done", "value" => "true"},
      %{"name" => "Won", "field" => "stage", "value" => "won"},
      %{"name" => "Lost", "field" => "stage", "value" => "lost"},
      %{"name" => "Named", "field" => "title", "value" => "x"},
      %{"name" => "Gone", "field" => "missing", "value" => true}
    ]
  }

  test "a view filters by a true-or-false or choice field; one that cannot is set aside" do
    assert Plan.views(@task) == [
             %{"name" => "All", "slug" => "all"},
             %{"name" => "Open", "slug" => "open", "field" => "done", "value" => false},
             %{"name" => "Done", "slug" => "done", "field" => "done", "value" => true},
             %{"name" => "Won", "slug" => "won", "field" => "stage", "value" => "won"}
           ]

    assert Enum.map(Plan.unusable_views(@task), & &1["name"]) == ~w(Lost Named Gone)
    assert Plan.views(%{"name" => "Note"}) == []
  end

  defmodule Domain do
    def list_tasks_for_visitor(visitor, opts) do
      send(self(), {:read, visitor, opts[:query]})
      {:ok, []}
    end

    def list_tasks(opts) do
      send(self(), {:read, opts[:actor], opts[:query]})
      {:ok, []}
    end
  end

  defp page_data(web, entity \\ @task, accounts \\ []) do
    source =
      apply(LagrangeGen.PageData, :source, [
        web,
        Domain,
        [entity],
        [%{"entity" => "Task"}] | accounts
      ])

    {_modules, diagnostics} = Code.with_diagnostics(fn -> Code.compile_string(source) end)

    assert diagnostics == []
    Module.concat(web, PageData)
  end

  describe "design/FR-364: a view is applied in the query, read from the address" do
    test "the address's view filters the rows and is the current view" do
      page_data = page_data(ViewsTest.Filtered)

      assert %{view: "open", tasks: []} = page_data.load("home", "v1", "open")
      assert_received {:read, "v1", query}
      assert query[:filter] == [done: false]

      assert %{view: "won"} = page_data.load("home", "v1", "won")
      assert_received {:read, "v1", query}
      assert query[:filter] == [stage: :won]
    end

    test "an unknown view, or none, shows the whole list (S2)" do
      page_data = page_data(ViewsTest.Unknown)

      for view <- ["closed", nil, "all"] do
        assert %{view: shown} = page_data.load("home", "v1", view)
        assert shown == if(view == "all", do: "all")
        assert_received {:read, "v1", query}
        refute Keyword.has_key?(query, :filter)
      end

      assert %{view: nil} = page_data.load("home", "v1")
    end

    test "a page reloads its rows for a view from its own assigns" do
      page_data = page_data(ViewsTest.Reloaded)

      assert %{view: "done"} = page_data.reload(%{page: "home", visitor_id: "v2"}, "done")
      assert_received {:read, "v2", query}
      assert query[:filter] == [done: true]
    end
  end

  test "a signed-in page reads a view as the person" do
    page_data = page_data(ViewsTest.Signed, Map.put(@task, "scope", "account"), [:accounts])
    who = %{user: %{id: "u1"}, visitor_id: "v1"}

    assert %{view: "open"} = page_data.reload(%{page: "home", who: who}, "open")
    assert_received {:read, %{id: "u1"}, query}
    assert query[:filter] == [done: false]
  end

  describe "the generated view test" do
    @names LagrangeApp.Naming.names("app")

    test "is written for a visitor's entity with a view by a field, and parses" do
      source = LagrangeGen.ViewTest.source(@names, "app", @task)

      assert {:ok, _quoted} = Code.string_to_quoted(source)
      assert source =~ "defmodule AppWeb.Views.TasksTest"
      assert source =~ ~s|done: false, title: "shown-" <> mark|
      assert source =~ ~s|done: true, title: "hidden-" <> mark|
      assert source =~ ~s|"?view=open"|
    end

    test "a choice view hides a row of another of its values" do
      task = Map.put(@task, "views", [%{"name" => "Won", "field" => "stage", "value" => "won"}])

      assert LagrangeGen.ViewTest.source(@names, "app", task) =~
               ~s|stage: :new, title: "hidden-" <> mark|
    end

    test "is not written where it could not seed or read the rows" do
      for entity <- [
            Map.put(@task, "scope", "account"),
            Map.put(@task, "views", [%{"name" => "All"}]),
            Map.put(@task, "relations", [
              %{"kind" => "belongs_to", "name" => "list", "target" => "List"}
            ]),
            Map.update!(
              @task,
              "fields",
              &Enum.reject(&1, fn field -> field["type"] == "string" end)
            )
          ] do
        assert LagrangeGen.ViewTest.source(@names, "app", entity) == nil
      end
    end
  end

  test "an application with no views keeps its page data as it was" do
    source =
      LagrangeGen.PageData.source(ViewsTest.Plain, Domain, [Map.delete(@task, "views")], [
        %{"entity" => "Task"}
      ])

    refute source =~ "view"
  end
end
