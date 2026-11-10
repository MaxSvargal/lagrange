defmodule LagrangeApp.ProbeTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias LagrangeApp.ProbeAccounts
  alias LagrangeApp.ProbeAccounts.{Memo, Note, PrivateItem, PublicItem, User}
  alias LagrangeApp.ProbeFixture.Content.Task

  @plan %{
    app: :probe_fixture,
    web: LagrangeApp.ProbeFixtureWeb,
    endpoint: LagrangeApp.ProbeFixtureWeb.Endpoint,
    repo: nil,
    accounts: LagrangeApp.ProbeFixture.Accounts
  }

  @accounts %{
    app: :probe_accounts,
    web: LagrangeApp.ProbeAccountsWeb,
    endpoint: LagrangeApp.ProbeAccountsWeb.Endpoint,
    repo: nil,
    accounts: ProbeAccounts
  }

  @others ~w(other_visitor other_account)

  setup do
    start_supervised!(LagrangeApp.ProbeFixtureWeb.Endpoint)
    start_supervised!(LagrangeApp.ProbeAccountsWeb.Endpoint)

    for resource <- [Task | Ash.Domain.Info.resources(ProbeAccounts)],
        row <- Ash.read!(resource, authorize?: false),
        do: Ash.destroy!(row, authorize?: false)

    :ok
  end

  defp report(plan \\ @plan) do
    lines =
      capture_io(fn -> LagrangeApp.Probe.report(plan) end)
      |> String.split("\n", trim: true)
      |> Enum.map(&JSON.decode!/1)

    Enum.reject(lines, &Map.has_key?(&1, "probed"))
  end

  defp owner do
    User |> Ash.read!(authorize?: false) |> Enum.min_by(& &1.ordinal)
  end

  defp seller, do: Ash.UUID.generate()

  describe "platform/FR-234" do
    @tag scenario: "platform/FR-234/S1"
    test "platform/FR-234/S1 another visitor's row carries none of the probe's ownership values" do
      LagrangeApp.Probe.findings(:edit_note, @accounts)
      owner = owner()
      notes = Ash.read!(Note, authorize?: false)
      signed_up = User |> Ash.read!(authorize?: false) |> MapSet.new(& &1.visitor_id)
      [own] = Enum.filter(notes, &(&1.visitor_id == owner.visitor_id))
      assert own.user_id == owner.id and is_binary(own.sample_of)

      foreign =
        Enum.filter(notes, &(&1.visitor_id && not MapSet.member?(signed_up, &1.visitor_id)))

      assert foreign != []

      for row <- foreign do
        assert row.visitor_id != own.visitor_id
        assert row.user_id != own.user_id
        assert row.sample_of == nil
      end
    end

    @tag scenario: "platform/FR-234/S2"
    test "platform/FR-234/S2 an update that refuses another owner's row is not a finding" do
      {_submitted, findings} = LagrangeApp.Probe.findings(:edit_note, @accounts)
      assert Enum.filter(findings, &(&1["check"] in @others)) == []
    end

    @tag scenario: "platform/FR-234/S3"
    test "platform/FR-234/S3 an update with no ownership check is still found" do
      {_submitted, findings} = LagrangeApp.Probe.findings(:rename_note, @accounts)

      assert [%{"check" => "other_visitor", "response" => "changed"} = finding] =
               Enum.filter(findings, &(&1["check"] in @others))

      {:ok, row} = Ash.get(Note, finding["tried"]["row"], authorize?: false)
      assert row.visitor_id != owner().visitor_id
    end
  end

  @tag scenario: "platform/FR-235/S1"
  test "platform/FR-235/S1 a signed-in probe updates a visitor row of its own" do
    {submitted, findings} = LagrangeApp.Probe.findings(:edit_memo, @accounts)
    owner = owner()

    assert "filled" in submitted
    assert Enum.filter(findings, &(&1["check"] == "form")) == []

    assert [%{user_id: user_id}] =
             Memo
             |> Ash.read!(authorize?: false)
             |> Enum.filter(&(&1.visitor_id == owner.visitor_id))

    assert user_id == owner.id
  end

  describe "platform/FR-236" do
    setup do
      Ash.Seed.seed!(PublicItem, %{name: "Lamp", user_id: seller()})
      Ash.Seed.seed!(PrivateItem, %{name: "Desk", user_id: seller()})
      :ok
    end

    @tag scenario: "platform/FR-236/S1"
    test "platform/FR-236/S1 an order on another seller's public item is not probed" do
      {submitted, findings} = LagrangeApp.Probe.findings(:order_public, @accounts)

      refute "foreign" in submitted
      assert Enum.filter(findings, &(&1["variant"] == "foreign")) == []

      assert [said] =
               for(
                 %{"check" => "not_probed", "operation" => "order_public"} = line <-
                   report(@accounts),
                 do: line
               )

      assert said["relation"] == "item_id"
      assert said["said"] =~ "every other owner's row is readable"
    end

    @tag scenario: "platform/FR-236/S2"
    test "platform/FR-236/S2 a private item is still tried, expecting a refusal" do
      {submitted, findings} = LagrangeApp.Probe.findings(:order_private, @accounts)

      assert "foreign" in submitted
      assert Enum.filter(findings, &(&1["variant"] == "foreign")) == []
    end
  end

  test "every finding says what the probe tried and the rule the result broke" do
    {_submitted, from_operation} = LagrangeApp.Probe.findings(:toggle_task, @plan)
    findings = report() ++ from_operation

    assert MapSet.new(findings, & &1["check"]) ==
             MapSet.new(~w(navigation link toggle submit))

    for finding <- findings do
      assert %{"tried" => %{"element" => element, "event" => event}} = finding
      assert element != "" and event != "", inspect(finding)
      assert is_binary(finding["expected"]) and finding["expected"] != "", inspect(finding)
      assert is_binary(finding["said"]) and finding["said"] != "", inspect(finding)
    end
  end

  test "a toggle that does not stay set names the page, the button, the row, the click and the rule" do
    {_submitted, findings} = LagrangeApp.Probe.findings(:toggle_task, @plan)

    assert [finding] = Enum.filter(findings, &(&1["check"] == "toggle"))
    assert finding["page"] == "/tasks"
    assert finding["response"] == "gone on reload"
    assert %{"element" => "Done", "event" => "click", "row" => id} = finding["tried"]
    assert finding["tried"]["params"]["done"] == "true"
    assert finding["said"] =~ ~s(clicking "Done" on row #{id} of /tasks)
    assert finding["expected"] == "a toggled value must still be set after a reload"
  end

  test "a page no link reaches names the page, the pages followed and the rule" do
    assert [finding] = Enum.filter(report(), &(&1["check"] == "navigation"))
    assert finding["page"] == "/reports"
    assert finding["missed_by"] == ["/", "/gone", "/tasks"]
    assert finding["said"] =~ "no link on /, /gone, /tasks leads to /reports"

    assert finding["tried"] == %{
             "element" => "every link on /, /gone, /tasks",
             "event" => "follow"
           }

    assert finding["expected"] ==
             "every page of the set must be linked from every page's navigation, starting at /"
  end
end
