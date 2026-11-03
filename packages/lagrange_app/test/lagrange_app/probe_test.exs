defmodule LagrangeApp.ProbeTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias LagrangeApp.ProbeFixture.Content.Task

  @plan %{
    app: :probe_fixture,
    web: LagrangeApp.ProbeFixtureWeb,
    endpoint: LagrangeApp.ProbeFixtureWeb.Endpoint,
    repo: nil,
    accounts: LagrangeApp.ProbeFixture.Accounts
  }

  setup do
    start_supervised!(LagrangeApp.ProbeFixtureWeb.Endpoint)
    Task |> Ash.read!(authorize?: false) |> Enum.each(&Ash.destroy!(&1, authorize?: false))
    :ok
  end

  defp report do
    lines =
      capture_io(fn -> LagrangeApp.Probe.report(@plan) end)
      |> String.split("\n", trim: true)
      |> Enum.map(&JSON.decode!/1)

    Enum.reject(lines, &Map.has_key?(&1, "probed"))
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
