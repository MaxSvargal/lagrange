defmodule LagrangeGen.TraitsTest do
  use ExUnit.Case, async: true

  alias LagrangeGen.Plan
  alias LagrangeGen.RecordPages
  alias LagrangeGen.Traits

  @router """
  defmodule CrmWeb.Router do
    use Phoenix.Router

    scope "/", CrmWeb do
      pipe_through :browser

      get "/", PageController, :home
    end
  end
  """

  defp plan(render, traits \\ %{"stages" => %{"field" => "stage", "closed" => ["won", "lost"]}}) do
    Plan.new(%{
      "render" => render,
      "entities" => [
        %{
          "name" => "Deal",
          "traits" => traits,
          "fields" => [
            %{"name" => "title", "type" => "string", "required" => true},
            %{
              "name" => "stage",
              "type" => "choice",
              "values" => ~w(lead qualified proposal won lost)
            }
          ]
        }
      ],
      "pages" => [%{"path" => "/"}],
      "operations" => [
        %{"slug" => "add_deal", "entity" => "Deal", "kind" => "create", "inputs" => ["title"]}
      ]
    })
  end

  defp render(plan), do: Plan.render(plan, app: "crm")
  defp flat(source), do: String.replace(source, ~r/\s+/, " ")

  describe "design/FR-372: an entity moves through stages" do
    test "the trait adds the history entity, the relation and the move on the record page" do
      expanded = Traits.expand(plan("plain"))
      deal = Enum.find(expanded.entities, &(&1["name"] == "Deal"))
      history = Enum.find(expanded.entities, &(&1["name"] == "DealStageChange"))

      assert deal["record_page"] == true

      assert %{"kind" => "has_many", "name" => "stage_changes", "target" => "DealStageChange"} in deal[
               "relations"
             ]

      assert %{"kind" => "belongs_to", "name" => "deal", "target" => "Deal"} in history[
               "relations"
             ]

      assert Enum.map(history["fields"], & &1["name"]) ==
               ~w(from_stage to_stage moved_by moved_at)

      assert %{"kind" => "update", "inputs" => ["stage"], "page" => "/deals/:id"} =
               Enum.find(expanded.operations, &(&1["slug"] == "move_deal"))

      assert Traits.expand(expanded) == expanded

      assert Traits.stages(deal) == %{
               field: "stage",
               values: ~w(lead qualified proposal won lost),
               closed: ~w(won lost)
             }
    end

    test "a move is recorded with its time and who made it, and the record page shows the history (S1)" do
      files = render(plan("plain"))

      resource = flat(files["lib/crm/content/deal.ex"])

      assert resource =~
               "change {LagrangeApp.Traits.StageHistory, field: :stage, history: Crm.Content.DealStageChange, link: :deal_id}, on: [:update]"

      assert files["lib/crm/content/deal_stage_change.ex"] =~ "attribute :moved_at, :utc_datetime"

      page = files["lib/crm_web/controllers/record_html.ex"]
      assert page =~ ~s(<section data-generated="history" id="stage_changes">)
      assert page =~ "<li :for={row <- Enum.reverse(@stage_changes)}>"
      assert page =~ ~s(<a href="/deals/board" data-generated="board">Board</a>)
      assert page =~ "CrmWeb.Forms.MoveDeal.form"
    end

    test "the board has a column per stage, closed stages apart, and next and previous moves as forms (S1)" do
      files = render(plan("plain"))
      page = files["lib/crm_web/controllers/record_html.ex"]

      assert page =~ "def deal_board(assigns) do"

      for stage <- ~w(lead qualified proposal won lost),
          do: assert(page =~ ~s(<section data-stage="#{stage}" id="stage-#{stage}">))

      [open, closed] = String.split(page, ~s(<div data-generated="closed">))
      assert open =~ ~s(data-stage="proposal")
      refute open =~ ~s(data-stage="won")
      assert closed =~ ~s(data-stage="lost")

      [lead | _rest] = String.split(open, ~s(data-stage="qualified"))
      assert lead =~ ~s(action="/actions/move_deal")
      assert lead =~ ~s(<input type="hidden" name="stage" value="qualified" />)
      assert lead =~ "Move to Qualified"
      refute lead =~ "Back to"

      assert flat(files["lib/crm_web/records.ex"]) =~ "def deal_board(visitor_id) do"

      assert files["lib/crm_web/controllers/record_controller.ex"] =~
               "def deal_board(conn, _params)"

      routed = RecordPages.routed(@router, Traits.expand(plan("plain")))
      [board, record] = Enum.map(["/deals/board", "/deals/:id"], &:binary.match(routed, &1))
      assert elem(board, 0) < elem(record, 0)

      board_test = files["test/crm_web/records/deals_board_test.exs"]
      assert board_test =~ "CrmWeb.Operations.submit("
      assert board_test =~ ":move_deal,"
      assert board_test =~ ~s("lead → qualified")
      assert board_test =~ ~s({:refused, [_ | _]})

      for {path, source} <- files, Path.extname(path) in [".ex", ".exs"] do
        assert {:ok, _quoted} = Code.string_to_quoted(source), path
      end
    end

    test "a web app's board is a LiveView whose moves submit to the operation" do
      files = render(plan("live"))
      live = files["lib/crm_web/live/deal_board_live.ex"]

      assert live =~ "Records.deal_board(who)"
      assert live =~ "CrmWeb.RecordHTML.deal_board(assigns)"
      assert files["lib/crm_web/controllers/record_html.ex"] =~ ~s(phx-submit="move_deal")

      assert RecordPages.routed(@router, Traits.expand(plan("live"))) =~
               ~s(live "/deals/board", DealBoardLive)

      assert {:ok, _quoted} = Code.string_to_quoted(live)
    end

    test "a stage outside the field's values is refused by the field's constraint (S2)" do
      resource = render(plan("plain"))["lib/crm/content/deal.ex"]
      assert resource =~ "constraints one_of: [:lead, :qualified, :proposal, :won, :lost]"
    end

    test "a stages trait with no choice field to move along adds nothing" do
      plan = plan("plain", ["stages"])

      plan = %{
        plan
        | entities:
            Enum.map(plan.entities, fn entity ->
              Map.update!(entity, "fields", &Enum.reject(&1, fn f -> f["type"] == "choice" end))
            end)
      }

      assert Traits.expand(plan) == plan
      refute Map.has_key?(render(plan), "lib/crm_web/records.ex")
    end
  end

  describe "design/FR-373: a record carries notes" do
    test "the trait adds the note entity in its record's scope and the form on the record page" do
      expanded =
        Traits.expand(organization(plan("plain", %{"notes" => true})))

      deal = Enum.find(expanded.entities, &(&1["name"] == "Deal"))
      note = Enum.find(expanded.entities, &(&1["name"] == "DealNote"))

      assert deal["record_page"] == true

      assert %{"kind" => "has_many", "name" => "notes", "target" => "DealNote"} in deal[
               "relations"
             ]

      assert note["scope"] == "organization"
      assert Enum.map(note["fields"], & &1["name"]) == ~w(body author)

      assert %{"kind" => "create", "inputs" => ["body", "deal"], "page" => "/deals/:id"} =
               Enum.find(expanded.operations, &(&1["slug"] == "add_deal_note"))

      refute Enum.any?(
               expanded.operations,
               &(&1["entity"] == "DealNote" and &1["kind"] != "create")
             )

      assert Traits.expand(expanded) == expanded
    end

    test "the record page shows the notes newest first with their author and time (S1)" do
      files = render(plan("plain", %{"notes" => true}))

      assert flat(files["lib/crm/content/deal_note.ex"]) =~
               "change {LagrangeApp.Traits.Author, field: :author}, on: [:create]"

      page = files["lib/crm_web/controllers/record_html.ex"]
      assert page =~ ~s(<section data-generated="notes" id="notes">)
      assert page =~ "<li :for={row <- Enum.reverse(@notes)}>"
      assert page =~ ~S[{row.author || "you"}, {shown(row.inserted_at)}]
      assert page =~ "CrmWeb.Forms.AddDealNote.form"

      notes_test = files["test/crm_web/records/deals_notes_test.exs"]
      assert notes_test =~ ":add_deal_note,"
      assert notes_test =~ ~s|status("another-visitor"|

      for {path, source} <- files, Path.extname(path) in [".ex", ".exs"] do
        assert {:ok, _quoted} = Code.string_to_quoted(source), path
      end
    end

    test "a note is read as its record is, so another organization's person sees none (S2)" do
      files = render(organization(plan("plain", %{"notes" => true})))
      note = flat(files["lib/crm/content/deal_note.ex"])
      deal = flat(files["lib/crm/content/deal.ex"])

      for scoped <- ["attribute :organization_id", "multitenancy do"] do
        assert deal =~ scoped
        assert note =~ scoped
      end
    end
  end

  describe "design/FR-374: a record is assigned to a member" do
    defp team(render) do
      plan = organization(plan(render, ["assignee"]))
      %{plan | items: ["accounts", "organizations"]}
    end

    test "the trait adds the assignee and its operation on the record page, only where rows are an organization's" do
      expanded = Traits.expand(team("plain"))
      deal = Enum.find(expanded.entities, &(&1["name"] == "Deal"))

      assert deal["record_page"] == true
      assert %{"name" => "assignee_id", "type" => "member"} in deal["fields"]

      assert %{"kind" => "update", "inputs" => ["assignee_id"], "page" => "/deals/:id"} =
               Enum.find(expanded.operations, &(&1["slug"] == "assign_deal"))

      assert Traits.expand(expanded) == expanded

      visitors = plan("plain", ["assignee"])
      assert Traits.expand(visitors) == visitors
    end

    test "the reader's assigned rows have their own view, and the record page shows and changes the assignee (S1)" do
      files = render(team("plain"))

      assert flat(files["lib/crm/content/deal.ex"]) =~ "attribute :assignee_id, :uuid"

      records = flat(files["lib/crm_web/records.ex"])
      assert records =~ "def deal_assigned(who) do"
      assert records =~ "assignee_id: user_id(who)"
      assert records =~ "members: members(who)"
      assert records =~ "Crm.Accounts.Teams.members(organization)"

      page = files["lib/crm_web/controllers/record_html.ex"]
      assert page =~ "def deal_assigned(assigns) do"
      assert page =~ ~s(<a href="/deals/assigned" data-generated="assigned">Assigned to me</a>)
      assert page =~ "{member(@members, @record.assignee_id)}"
      assert page =~ ~s(CrmWeb.Forms.AssignDeal.form)
      assert page =~ ~s(links={%{"assignee_id" => @members}})

      assert files["lib/crm_web/forms/assign_deal.ex"] =~ "<option :for={member <- @links"

      routed = RecordPages.routed(@router, Traits.expand(team("plain")))
      [assigned, record] = Enum.map(["/deals/assigned", "/deals/:id"], &:binary.match(routed, &1))
      assert elem(assigned, 0) < elem(record, 0)

      assert files["test/crm_web/records/deals_assignee_test.exs"] =~
               "Records.deal_assigned(colleague).rows == []"

      for {path, source} <- files, Path.extname(path) in [".ex", ".exs"] do
        assert {:ok, _quoted} = Code.string_to_quoted(source), path
      end

      assert render(team("live"))["lib/crm_web/live/deal_assigned_live.ex"] =~
               "Records.deal_assigned(who)"
    end

    test "an assignee outside the row's organization is refused by the membership check (S2)" do
      resource = flat(render(team("plain"))["lib/crm/content/deal.ex"])

      assert resource =~
               "change {LagrangeApp.Traits.Member, field: :assignee_id, teams: Crm.Accounts.Teams}"

      assert files_test(team("plain")) =~ "{:refused, [_ | _]}"
    end
  end

  defp files_test(plan), do: render(plan)["test/crm_web/records/deals_assignee_test.exs"]

  describe "design/FR-375: files can be attached to a record" do
    defp attached(render, settings \\ %{"field" => "contract", "types" => ["pdf"], "max_mb" => 1}) do
      plan = plan(render, %{"files" => settings})

      update = %{
        "slug" => "edit_deal",
        "entity" => "Deal",
        "kind" => "update",
        "inputs" => ["title"],
        "page" => "/deals/:id"
      }

      %{plan | operations: plan.operations ++ [update]}
    end

    test "the trait adds the file entity removed with its record, and the field to the forms" do
      expanded = Traits.expand(attached("plain"))
      deal = Enum.find(expanded.entities, &(&1["name"] == "Deal"))
      file = Enum.find(expanded.entities, &(&1["name"] == "DealFile"))

      assert deal["record_page"] == true
      assert %{"name" => "contract", "type" => "file", "types" => ["pdf"]} in deal["fields"]
      assert Enum.map(file["fields"], & &1["name"]) == ~w(field name content_type size data)

      for slug <- ~w(add_deal edit_deal) do
        assert "contract" in Enum.find(expanded.operations, &(&1["slug"] == slug))["inputs"]
      end

      assert Traits.expand(expanded) == expanded

      files = render(attached("plain"))
      assert flat(files["lib/crm/content/deal_file.ex"]) =~ "reference :deal, on_delete: :delete"

      assert flat(files["lib/crm/content/deal.ex"]) =~
               "change {LagrangeApp.Traits.Attach, field: :contract, file: Crm.Content.DealFile, " <>
                 "link: :deal_id, max_bytes: 1048576, types: [\"pdf\"]}"
    end

    test "a field of type file carries the trait without naming it" do
      plan = plan("plain", %{})
      [deal] = plan.entities
      deal = %{deal | "fields" => deal["fields"] ++ [%{"name" => "scan", "type" => "file"}]}

      assert %{fields: ["scan"], max_bytes: 10_485_760, types: []} = Traits.files(deal)

      assert Enum.any?(
               Traits.expand(%{plan | entities: [deal]}).entities,
               &(&1["name"] == "DealFile")
             )
    end

    test "both renders send the file, and the record page offers it for download (S1)" do
      plain = render(attached("plain"))

      form = plain["lib/crm_web/forms/add_deal.ex"]
      assert form =~ ~s(enctype="multipart/form-data")
      assert form =~ ~s(<input type="file")
      assert form =~ ~s(accept=".pdf")

      assert plain["lib/crm_web/controllers/record_html.ex"] =~
               ~s(href={"/deals/" <> @record.id <> "/files/contract"})

      assert plain["lib/crm_web/controllers/file_controller.ex"] =~ "Records.deal(id,"

      assert RecordPages.routed(@router, Traits.expand(attached("plain"))) =~
               ~s(get "/deals/:id/files/:field", FileController, :deal)

      assert plain["test/crm_web/records/deals_files_test.exs"] =~
               "another visitor cannot download it"

      assert plain["lib/crm/content/deal.ex"] =~ "argument :contract, :term, allow_nil?: true"
      refute flat(plain["lib/crm_web/operations.ex"]) =~ ~s(inputs: ["title", "contract"])

      live = render(attached("live"))

      assert live["lib/crm_web/forms/add_deal.ex"] =~
               "<.live_file_input :if={@uploads[:contract]}"

      assert live["lib/crm_web/forms/add_deal.ex"] =~ ~s(phx-change="uploading")
      assert live["lib/crm_web/uploads.ex"] =~ "@uploads %{contract: 1_048_576}"
      assert live["lib/crm_web/live/deal_record_live.ex"] =~ "CrmWeb.Uploads.taken(socket)"

      for {path, source} <- Map.merge(plain, live), Path.extname(path) in [".ex", ".exs"] do
        assert {:ok, _quoted} = Code.string_to_quoted(source), path
      end
    end

    test "a download is served only through the record's read (S2)" do
      controller = flat(render(attached("plain"))["lib/crm_web/controllers/file_controller.ex"])

      assert controller =~ "defp sent(conn, nil, _file, _link, _field), do: not_found(conn)"
      assert controller =~ "put_status(:not_found)"
    end
  end

  defp organization(plan) do
    %{plan | entities: Enum.map(plan.entities, &Map.put(&1, "scope", "organization"))}
  end
end
