defmodule Lagrange.Promoted.ReplayRunsFromRecordings.RequestKeyTest do
  @moduledoc """
  Promoted out of the archived change replay-runs-from-recordings.

  `engine/FR-419/S1` -- the same request in two runs has one key.
  `engine/FR-419/S2` -- each component changes the key.
  `engine/FR-419/S3` -- run-scoped values are normalised out.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Lagrange.Engine.Executor.Request
  alias Lagrange.Engine.Key

  @components [:input_key, :call, :ordinal, :executor, :version, :request]

  defp request(run_id, workspace, session) do
    %{
      prompt: "Plan the screen for run #{run_id}. Files are in #{workspace}/app.",
      profile: %{tier: :balanced, effort: :high, max_turns: 12},
      files: ["#{workspace}/app/notes.md"],
      session_id: session,
      run_id: run_id,
      workspace: workspace
    }
  end

  defp key_of(request, overrides \\ %{}) do
    %{
      input_key: "in:7f1c",
      call: :plan,
      ordinal: 1,
      executor: :model_harness,
      version: "1",
      request: Request.canonical(request)
    }
    |> Map.merge(overrides)
    |> Key.derive()
  end

  @tag subject: "Lagrange.Engine.Executor.Request/two-runs-making-same-request"
  property "two runs making the same request get the same key" do
    check all(
            a <- StreamData.string(:alphanumeric, min_length: 6),
            b <- StreamData.string(:alphanumeric, min_length: 6),
            a != b
          ) do
      one = request(a, "/srv/axonn/runs/#{a}/ws", "sess-#{a}")
      two = request(b, "/srv/axonn/runs/#{b}/ws", "sess-#{b}")

      assert key_of(one) == key_of(two)
    end
  end

  @tag subject: "Lagrange.Engine.Executor.Request/each-component-changes-key-and"
  test "each component changes the key, and the diff names it" do
    base_request = request("r1", "/srv/axonn/runs/r1/ws", "s1")
    base = key_of(base_request)

    changed = %{
      input_key: "in:0000",
      call: :settle,
      ordinal: 2,
      executor: :tool,
      version: "2",
      request: Request.canonical(%{base_request | prompt: "Plan another screen."})
    }

    for component <- @components do
      other = key_of(base_request, Map.take(changed, [component]))

      refute other == base, "#{component} did not change the key"
      assert Key.diff(base, other) == [component]
    end
  end

  @tag subject: "Lagrange.Engine.Executor.Request/canonical-request-holds-no-run"
  test "the canonical request holds no run id, workspace path or session id" do
    run_id = "0198f2c4-run"
    workspace = "/srv/axonn/runs/#{run_id}/ws"
    session = "sess-91"

    canonical =
      request(run_id, workspace, session) |> Request.canonical() |> :erlang.term_to_binary()

    for value <- [run_id, workspace, session] do
      refute :binary.match(canonical, value) != :nomatch, "canonical request holds #{value}"
    end

    other = request("another-run", "/srv/axonn/runs/another-run/ws", "sess-2")
    assert Request.digest(request(run_id, workspace, session)) == Request.digest(other)
  end
end
