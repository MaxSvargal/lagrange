defmodule Lagrange.Observability.RunsTest do
  @moduledoc "A machine's forwarded run events become run states (`observability/FR-040`, `observability/FR-041`)."
  use Lagrange.Observability.DataCase, async: true

  require Ash.Query

  alias Lagrange.Observability
  alias Lagrange.Observability.{State, StateEvent}
  alias Lagrange.Observability.Test.Otlp

  setup do
    name = "mac-#{System.unique_integer([:positive])}"
    source = Observability.enroll_source!(name, :orchestrator, "max", authorize?: false)
    %{source: source, token: source.__metadata__.token}
  end

  defp event(kind, at, data, actor \\ "orchestrator") do
    %{
      "body" =>
        Otlp.any(%{
          "kind" => kind,
          "repo" => "lagrange",
          "lane" => "main",
          "actor" => actor,
          "sha" => "abc",
          "at" => at,
          "data" => data
        })
    }
  end

  defp post(token, records, seq) do
    body = %{"resourceLogs" => [%{"scopeLogs" => [%{"logRecords" => records}]}]}
    assert Otlp.post("/logs", token, body, seq).status == 200
  end

  defp value(kind, key) do
    State
    |> Ash.Query.filter(subject_kind == ^kind and subject_key == ^key)
    |> Ash.read_one!(authorize?: false)
    |> then(&(&1 && &1.value))
  end

  defp history(kind, key) do
    StateEvent
    |> Ash.Query.for_read(:history, %{subject_kind: kind, subject_key: key})
    |> Ash.read!(authorize?: false)
    |> Enum.map(&{&1.from["status"], &1.to["status"]})
  end

  defp agent(phase, id, extra \\ %{}),
    do:
      Map.merge(
        %{"phase" => phase, "agent" => id, "agent_type" => "Explore", "session" => "s1"},
        extra
      )

  @tag scenario: "observability/FR-040/S2"
  test "a subagent stop closes its run", %{
    source: source,
    token: token
  } do
    post(
      token,
      [
        event("agent_run", "2026-11-24T10:00:00Z", agent("start", "a1")),
        event("agent_run", "2026-11-24T10:01:00Z", agent("stop", "a1"))
      ],
      1
    )

    key = "#{source.name}/a1"
    assert history("agent.run", key) == [{"running", "closed"}]

    assert %{"status" => "closed", "kind" => "Explore", "since" => "2026-11-24T10:00:00Z"} =
             value("agent.run", key)
  end

  test "a subagent with no stop closes a day after its start", %{source: source, token: token} do
    long_ago = DateTime.utc_now() |> DateTime.add(-2, :day) |> DateTime.to_iso8601()
    now = DateTime.utc_now() |> DateTime.to_iso8601()

    post(token, [event("agent_run", long_ago, agent("start", "old"))], 1)
    post(token, [event("agent_run", now, agent("start", "new"))], 2)

    assert %{"status" => "closed"} = value("agent.run", "#{source.name}/old")
    assert %{"status" => "running"} = value("agent.run", "#{source.name}/new")
  end

  test "a loop's subagent events derive nothing: its reporter sends them", %{
    source: source,
    token: token
  } do
    post(token, [event("agent_run", "2026-11-24T10:00:00Z", agent("start", "l1"), "loop")], 1)

    assert value("agent.run", "#{source.name}/l1") == nil
  end

  defp deploy(phase, target, extra \\ %{}),
    do: Map.merge(%{"phase" => phase, "target" => target, "sha" => "abc123"}, extra)

  @tag scenario: "observability/FR-041/S1"
  test "a deploy is running, then done", %{
    source: source,
    token: token
  } do
    key = "#{source.name}/staging"
    since = ago(240)
    until = ago(0)
    post(token, [event("deploy_run", since, deploy("start", "staging"))], 1)

    assert %{"status" => "running", "since" => ^since, "sha" => "abc123"} =
             value("deploy.run", key)

    post(
      token,
      [
        event(
          "deploy_run",
          until,
          deploy("end", "staging", %{"outcome" => "ok"})
        )
      ],
      2
    )

    assert %{"status" => "ok", "until" => ^until} = value("deploy.run", key)
    assert history("deploy.run", key) == [{"running", "ok"}]
  end

  test "a failed deploy closes failed, not ok", %{source: source, token: token} do
    post(
      token,
      [
        event("deploy_run", "2026-11-24T10:00:00Z", deploy("start", "prod")),
        event(
          "deploy_run",
          "2026-11-24T10:01:00Z",
          deploy("end", "prod", %{"outcome" => "failed"})
        )
      ],
      1
    )

    assert %{"status" => "failed"} = value("deploy.run", "#{source.name}/prod")
  end

  defp ago(seconds),
    do:
      DateTime.utc_now()
      |> DateTime.add(-seconds)
      |> DateTime.truncate(:second)
      |> DateTime.to_iso8601()
end
