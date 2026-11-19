defmodule Lagrange.Observability.LiveTest do
  @moduledoc "A kept batch is published once to its source's topic (`observability/FR-021`)."
  use Lagrange.Observability.DataCase, async: true

  alias Lagrange.Observability
  alias Lagrange.Observability.Batch
  alias Lagrange.Observability.Live
  alias Lagrange.Observability.Test.Otlp

  @tag scenario: "observability/FR-021/S1"
  test "a subscriber hears a batch once" do
    source =
      Observability.enroll_source!("live-#{System.unique_integer([:positive])}", :server, "ops",
        authorize?: false
      )

    :ok = Live.subscribe(Live.source_topic(source.id))
    token = source.__metadata__.token
    seq = System.system_time(:microsecond)
    body = Otlp.metrics([{"system.cpu.utilization", "1", 0.5, %{}}])

    assert Otlp.post("/metrics", token, body, seq).status == 200

    assert {:error, _duplicate} =
             Batch
             |> Ash.Changeset.for_create(
               :receive,
               %{
                 source_id: source.id,
                 seq: seq,
                 payload: %{"kind" => "metrics", "records" => []}
               },
               authorize?: false
             )
             |> Ash.create()

    source_id = source.id
    assert_receive {:batch, ^source_id, ^seq}
    refute_receive {:batch, ^source_id, _}, 100
  end

  @tag scenario: "observability/FR-021/S1"
  test "a subscriber hears a state change once" do
    kind = "live.kind-#{System.unique_integer([:positive])}"
    :ok = Live.subscribe(Live.state_topic(kind))

    for status <- ["up", "up", "down", "down"],
        do: Observability.put_state!(kind, "dev1", %{"status" => status}, authorize?: false)

    assert_receive {:state, "dev1", %{"status" => "up"}, %{"status" => "down"}}
    refute_receive {:state, "dev1", _, _}, 100
  end
end
