defmodule Lagrange.Observability.MergeSourceTest do
  @moduledoc "A per-product source merges into the machine's (`observability/FR-029/S2`)."
  use Lagrange.Observability.DataCase, async: true

  require Ash.Query

  alias Lagrange.Observability
  alias Lagrange.Observability.Commands
  alias Lagrange.Observability.Event
  alias Lagrange.Observability.Events
  alias Lagrange.Observability.Source
  alias Lagrange.Observability.Test.Otlp

  @tag scenario: "observability/FR-029/S2"
  test "a per-product source merges into the machine's" do
    suffix = System.unique_integer([:positive])
    machine = Observability.enroll_source!("dev1-#{suffix}", :server, "ops", authorize?: false)

    product =
      Observability.enroll_source!("dev1-resher-#{suffix}", :server, "ops", authorize?: false)

    now = DateTime.utc_now()
    seq = DateTime.to_unix(now, :microsecond)
    Events.put(product.id, seq, for(i <- 1..50, do: record("e-#{i}", now)))
    Events.put(machine.id, seq, for(i <- 41..50, do: record("e-#{i}", now)))

    assert {:ok, %{moved: 40, skipped: 10}} =
             Observability.merge_source(product.name, machine.name)

    assert event_ids(machine) == Enum.sort(for(i <- 1..50, do: "e-#{i}"))
    assert event_ids(product) == []

    revoked =
      Source |> Ash.Query.filter(id == ^product.id) |> Ash.read_one!(authorize?: false)

    assert revoked.revoked_at
    assert Otlp.post("/logs", product.__metadata__.token, Otlp.logs([]), seq + 1).status == 401

    assert {:ok, message} = Commands.merge(product.name, machine.name)
    assert message =~ "moved 0"
    assert length(event_ids(machine)) == 50
  end

  defp record(id, at) do
    %{
      "kind" => "event",
      "repo" => "resher",
      "envelope" => %{"id" => id, "at" => DateTime.to_iso8601(at), "kind" => "lane_note"}
    }
  end

  defp event_ids(source) do
    Event
    |> Ash.Query.filter(source_id == ^source.id)
    |> Ash.read!(authorize?: false)
    |> Enum.map(& &1.event_id)
    |> Enum.sort()
  end
end
