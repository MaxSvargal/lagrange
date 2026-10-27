defmodule LagrangeGen.RecordPagesTest do
  use ExUnit.Case, async: true

  alias LagrangeGen.Plan
  alias LagrangeGen.RecordPages

  @router """
  defmodule CrmWeb.Router do
    use Phoenix.Router

    scope "/", CrmWeb do
      pipe_through :browser

      get "/", PageController, :home
    end
  end
  """

  defp plan(render, scope \\ "visitor") do
    Plan.new(%{
      "render" => render,
      "entities" => [
        %{
          "name" => "Company",
          "scope" => scope,
          "record_page" => true,
          "fields" => [
            %{"name" => "name", "type" => "string"},
            %{"name" => "size", "type" => "integer"}
          ],
          "relations" => [%{"kind" => "has_many", "name" => "contacts", "target" => "Contact"}]
        },
        %{
          "name" => "Contact",
          "scope" => scope,
          "record_page" => true,
          "fields" => [%{"name" => "name", "type" => "string"}],
          "relations" => [%{"kind" => "belongs_to", "name" => "company", "target" => "Company"}]
        },
        %{"name" => "Tag", "scope" => scope, "fields" => [%{"name" => "label"}]}
      ],
      "pages" => [%{"path" => "/"}],
      "operations" => [
        %{
          "slug" => "add_company",
          "entity" => "Company",
          "kind" => "create",
          "inputs" => ["name"]
        },
        %{
          "slug" => "rename_company",
          "entity" => "Company",
          "kind" => "update",
          "inputs" => ["name"]
        },
        %{"slug" => "delete_company", "entity" => "Company", "kind" => "delete"},
        %{
          "slug" => "add_contact",
          "entity" => "Contact",
          "kind" => "create",
          "inputs" => ["name"]
        }
      ]
    })
  end

  defp render(plan), do: Plan.render(plan, app: "crm")

  defp flat(source), do: String.replace(source, ~r/\s+/, " ")

  describe "design/FR-370: a record has its own page" do
    test "a company's page shows its fields and its contacts, each a link to its own page (S1)" do
      files = render(plan("plain"))
      page = files["lib/crm_web/controllers/record_html.ex"]

      assert page =~ "def company(assigns) do"
      assert page =~ "{shown(@record.size)}"

      assert page =~
               ~s(<li :for={row <- @contacts}><a href={"/contacts/" <> row.id}>{row.name}</a></li>)

      assert page =~ "CrmWeb.Forms.RenameCompany.form"
      assert page =~ "CrmWeb.Forms.DeleteCompany.form"
      refute page =~ "def tag(assigns)"

      records = flat(files["lib/crm_web/records.ex"])
      assert records =~ "def company(id, visitor_id) do"
      assert records =~ "Crm.Content.list_companies_for_visitor(visitor_id, query)"
      assert records =~ "end, company_id: id )"

      assert flat(files["lib/crm_web/controllers/record_controller.ex"]) =~
               ~s|def company(conn, %{"id" => id}), do: show(conn, :company, Records.company(id, get_session(conn, :visitor_id)))|

      assert files["lib/crm_web/forms/add_company.ex"] =~
               ~s(<a href={"/companies/" <> record.id}>{record.name}</a>)

      assert files["lib/crm_web/forms/add_contact.ex"] =~ ~s(<a href={"/contacts/" <> record.id}>)

      test = files["test/crm_web/records/companies_test.exs"]
      assert test =~ ~S|assert html =~ ~s(href="/contacts/#{row.id}")|
      assert test =~ "company_id: record.id"
      refute Map.has_key?(files, "test/crm_web/records/tags_test.exs")

      routed = RecordPages.routed(@router, plan("plain"))
      assert routed =~ ~s(    get "/companies/:id", RecordController, :company\n)
      assert routed =~ ~s(    get "/contacts/:id", RecordController, :contact\n)
      assert RecordPages.routed(routed, plan("plain")) == routed

      for {path, source} <- files, Path.extname(path) in [".ex", ".exs"] do
        assert {:ok, _quoted} = Code.string_to_quoted(source), path
      end
    end

    test "a web app serves record pages as LiveViews that answer their own forms" do
      files = render(plan("live"))
      live = files["lib/crm_web/live/company_record_live.ex"]

      assert flat(live) =~ ~s|def mount(%{"id" => id}, session, socket)|
      assert live =~ "CrmWeb.RecordHTML.company(assigns)"
      assert live =~ ~s(@left_for %{delete_company: "/"})
      refute Map.has_key?(files, "lib/crm_web/controllers/record_controller.ex")

      assert RecordPages.routed(@router, plan("live")) =~
               ~s(live "/companies/:id", CompanyRecordLive)

      assert {:ok, _quoted} = Code.string_to_quoted(live)
    end

    test "a create whose page is a record page sits there with its link pinned to the record" do
      plan = plan("plain")

      operations =
        Enum.map(plan.operations, fn
          %{"slug" => "add_contact"} = operation ->
            Map.merge(operation, %{"inputs" => ["name", "company"], "page" => "/companies/:id"})

          operation ->
            operation
        end)

      files = render(%{plan | operations: operations})
      page = files["lib/crm_web/controllers/record_html.ex"]

      assert page =~
               ~s(<CrmWeb.Forms.AddContact.form values={@values} errors={@errors} page={@page} pinned={%{"company_id" => @record.id}})

      form = files["lib/crm_web/forms/add_contact.ex"]

      assert form =~
               ~S|<input :if={Map.has_key?(@pinned, "company_id")} type="hidden" name="company_id" value={@pinned["company_id"]} />|

      assert form =~ ~S|<select :if={not Map.has_key?(@pinned, "company_id")}|
      assert RecordPages.on_record?(Enum.find(operations, &(&1["slug"] == "add_contact")))
      refute RecordPages.on_record?(Enum.find(operations, &(&1["slug"] == "add_company")))
    end

    test "a plan without record pages builds none" do
      plan = plan("plain")
      plan = %{plan | entities: Enum.map(plan.entities, &Map.delete(&1, "record_page"))}
      files = render(plan)

      refute Map.has_key?(files, "lib/crm_web/records.ex")
      refute files["lib/crm_web/forms/add_company.ex"] =~ "<a href="
      assert RecordPages.routed(@router, plan) == @router
    end

    test "a record outside the visitor's scope is nil, answered as not found (S2)" do
      files = render(plan("plain", "organization"))
      records = flat(files["lib/crm_web/records.ex"])

      assert records =~ "def company(id, who) do"

      assert records =~
               "records(as(member(who), fn opts -> Crm.Content.list_companies(opts) end), id: id)"

      assert records =~ "_not_found -> nil"

      controller = flat(files["lib/crm_web/controllers/record_controller.ex"])
      assert controller =~ "Records.company(id, conn.assigns.who)"

      assert controller =~
               ~s|defp show(conn, _page, nil), do: conn \|> put_status(:not_found) \|> text("Not found")|

      live = render(plan("live", "organization"))["lib/crm_web/live/company_record_live.ex"]
      assert live =~ "CrmWeb.Who.from_session(session)"
      assert live =~ "raise CrmWeb.Records.NotFound"
    end

    test "the layout links each board and assigned view, once however often it is built" do
      plan = LagrangeGen.Traits.expand(LagrangeGen.Recipes.plan("crm"))
      linked = RecordPages.linked("{@inner_content}\n", plan)

      assert linked =~ ~s(<a href="/deals/board">Deals board</a>)
      assert linked =~ ~s(<a href="/deals/assigned">Deals assigned to me</a>)
      assert linked =~ ~r/<\/nav>\n\{@inner_content\}/
      assert RecordPages.linked(linked, plan) == linked
      assert RecordPages.linked("{@inner_content}\n", plan("plain")) == "{@inner_content}\n"
    end
  end
end
