defmodule AxonnGen.TraitsTest do
  use ExUnit.Case, async: true

  alias AxonnGen.Plan
  alias AxonnGen.RecordPages
  alias AxonnGen.Traits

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
               "change {AxonnApp.Traits.StageHistory, field: :stage, history: Crm.Content.DealStageChange, link: :deal_id}, on: [:update]"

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
               "change {AxonnApp.Traits.Author, field: :author}, on: [:create]"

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

  defp organization(plan) do
    %{plan | entities: Enum.map(plan.entities, &Map.put(&1, "scope", "organization"))}
  end
end
