defmodule LagrangeGen.ListsTest do
  use ExUnit.Case, async: true

  alias LagrangeGen.Plan

  defmodule Listy.Content do
    def list_contacts_for_visitor(_visitor, opts), do: read(:contacts, opts)
    def list_tags(opts), do: read(:tags, opts)

    defp read(table, opts) do
      send(self(), {table, opts[:query]})
      rows = Process.get({:rows, table}, [])
      limit = opts[:query][:limit]
      {:ok, if(limit, do: Enum.take(rows, limit), else: rows)}
    end
  end

  defp plan(list) do
    Plan.new(%{
      "render" => "plain",
      "entities" => [
        %{
          "name" => "Contact",
          "list" => list,
          "views" => [%{"name" => "Starred", "field" => "starred", "value" => true}],
          "fields" => [
            %{"name" => "name", "type" => "string"},
            %{"name" => "email", "type" => "string"},
            %{"name" => "age", "type" => "integer"},
            %{"name" => "starred", "type" => "boolean"}
          ]
        },
        %{"name" => "Tag", "fields" => [%{"name" => "label", "type" => "string"}]}
      ],
      "pages" => [%{"path" => "/"}],
      "operations" => [
        %{
          "slug" => "add_contact",
          "entity" => "Contact",
          "kind" => "create",
          "inputs" => ["name"]
        }
      ]
    })
  end

  defp page_data(files) do
    source =
      files["lib/listy_web/page_data.ex"]
      |> String.replace(
        "ListyWeb.PageData",
        inspect(__MODULE__) <> ".PageData#{System.unique_integer([:positive])}"
      )
      |> String.replace("Listy.Content", inspect(Listy.Content))

    [{module, _binary}] = Code.compile_string(source)
    module
  end

  defp read(module, params, rows \\ []) do
    Process.put({:rows, :contacts}, rows)
    assigns = module.load("home", "visitor", params["view"], params)
    assert_received {:contacts, query}
    {assigns, query}
  end

  describe "design/FR-371: a list is searched, sorted and paged in its address" do
    setup do
      files =
        Plan.render(plan(%{"search" => true, "sort" => ["name", "age"], "per_page" => 20}),
          app: "listy"
        )

      %{files: files, module: page_data(files)}
    end

    test "a search matches the text fields case-insensitively, in the query (S1)", %{
      module: module
    } do
      {assigns, query} = read(module, %{"q" => "  ANN "})

      search = inspect(Keyword.fetch!(query, :filter))
      assert search =~ ~r/contains\(string_downcase\(name\),\s+"ann"\)/
      assert search =~ ~r/contains\(string_downcase\(email\),\s+"ann"\)/
      refute search =~ "age"
      assert assigns.list["contacts"].q == "  ANN "
      assert assigns.list["contacts"].search
    end

    test "an empty search reads every row", %{module: module} do
      {_assigns, query} = read(module, %{"q" => " "})

      refute Keyword.has_key?(query, :filter)
    end

    test "sort reads either way by a sortable field only", %{module: module} do
      assert {_assigns, query} = read(module, %{"sort" => "-age"})
      assert query[:sort] == [age: :desc, inserted_at: :asc]

      assert {_assigns, query} = read(module, %{"sort" => "email"})
      assert query[:sort] == [inserted_at: :asc]
    end

    test "the second page reads rows 21 to 40, and the third rows 41 to 45 (S2)", %{
      module: module
    } do
      rows = Enum.map(1..45, &%{n: &1})

      {assigns, query} = read(module, %{"page" => "2"}, Enum.drop(rows, 20))
      assert query[:offset] == 20
      assert query[:limit] == 21
      assert Enum.map(assigns.contacts, & &1.n) == Enum.to_list(21..40)
      assert assigns.list["contacts"].more

      {assigns, query} = read(module, %{"page" => "3"}, Enum.drop(rows, 40))
      assert query[:offset] == 40
      assert Enum.map(assigns.contacts, & &1.n) == Enum.to_list(41..45)
      refute assigns.list["contacts"].more

      {_assigns, query} = read(module, %{"page" => "nonsense"})
      assert query[:offset] == 0
    end

    test "the search composes with a view", %{module: module} do
      {assigns, query} = read(module, %{"view" => "starred", "q" => "ann"})

      assert [{:filter, search}, {:filter, [starred: true]} | _rest] = query
      assert inspect(search) =~ "contains"
      assert assigns.view == "starred"
      assert assigns.list["contacts"].view == "starred"
    end

    test "a list without search, sort or pages reads as before", %{module: module} do
      module.load("home", "visitor")
      assert_received {:tags, [sort: [inserted_at: :asc]]}
    end

    test "the controls and the list test are built and parse", %{files: files} do
      controls = files["lib/listy_web/lists.ex"]
      assert controls =~ ~s(name="q")
      assert controls =~ ~s(rel="next")
      assert {:ok, _ast} = Code.string_to_quoted(controls)

      test = files["test/listy_web/lists/contacts_test.exs"]
      assert test =~ ~s|listed(path <> "?q=ANN")|
      assert test =~ ~s|"?page=2" <> "&sort=name"|
      assert {:ok, _ast} = Code.string_to_quoted(test)
    end
  end

  test "a plan with no list builds no controls and keeps PageData as it was" do
    files = Plan.render(plan(nil), app: "listy")

    refute Map.has_key?(files, "lib/listy_web/lists.ex")
    refute files["lib/listy_web/page_data.ex"] =~ "listing"
  end
end
