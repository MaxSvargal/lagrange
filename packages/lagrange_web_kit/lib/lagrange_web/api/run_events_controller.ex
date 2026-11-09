defmodule LagrangeWeb.Api.RunEventsController do
  @moduledoc """
  `GET /api/v1/runs/:id/events`: the run's events as server-sent events
  (`api/FR-004`). It subscribes before reading history after
  `Last-Event-ID`, so no event falls between the two, and the subscription
  drops any sequence number already sent. The stream closes once the run is
  finished; a comment every 15 seconds keeps proxies from closing it first.
  """
  @moduledoc tier: :public
  use LagrangeWeb, :controller

  alias Lagrange.Engine
  alias Lagrange.Engine.Port.AgentRuns
  alias Lagrange.Engine.Port.RunView
  alias LagrangeWeb.Api.Errors

  @heartbeat_ms 15_000

  def show(conn, %{"id" => run_id}) do
    scope = conn.assigns.scope

    case AgentRuns.subscribe(run_id, scope: scope, after_seq: last_event_id(conn)) do
      {:ok, subscription, history} ->
        conn
        |> put_resp_content_type("text/event-stream", nil)
        |> put_resp_header("cache-control", "no-cache")
        |> put_resp_header("x-accel-buffering", "no")
        |> send_chunked(200)
        |> deliver(history)
        |> stream(subscription, run_id, scope)

      {:error, _not_visible} ->
        Errors.send_errors(conn, 404, [Errors.not_found()])
    end
  end

  defp stream({:error, conn}, subscription, _run_id, _scope), do: close(conn, subscription)

  defp stream({:ok, conn}, subscription, run_id, scope) do
    if finished?(run_id, scope) do
      close(conn, subscription)
    else
      receive do
        message ->
          case AgentRuns.absorb(subscription, message) do
            {:ok, subscription, events} ->
              conn |> deliver(events) |> stream(subscription, run_id, scope)

            :ignore ->
              stream({:ok, conn}, subscription, run_id, scope)
          end
      after
        @heartbeat_ms ->
          conn |> send_frame(": keep-alive\n\n") |> stream(subscription, run_id, scope)
      end
    end
  end

  defp close(conn, subscription) do
    AgentRuns.unsubscribe(subscription)
    conn
  end

  defp finished?(run_id, scope) do
    case Engine.get_run(run_id, scope: scope, query: [select: [:state]]) do
      {:ok, run} -> run.state in RunView.terminal_states()
      {:error, _gone} -> true
    end
  end

  defp deliver(conn, events) do
    Enum.reduce_while(events, {:ok, conn}, fn event, {:ok, conn} ->
      case send_frame(conn, frame(event)) do
        {:ok, conn} -> {:cont, {:ok, conn}}
        {:error, conn} -> {:halt, {:error, conn}}
      end
    end)
  end

  defp send_frame(conn, frame) do
    case chunk(conn, frame) do
      {:ok, conn} -> {:ok, conn}
      {:error, _closed} -> {:error, conn}
    end
  end

  defp frame(event) do
    data = %{
      "id" => event.id,
      "run_id" => event.run_id,
      "seq" => event.seq,
      "kind" => to_string(event.kind),
      "stage_id" => event.stage_id,
      "payload" => event.payload,
      "occurred_at" => iso8601(event.occurred_at)
    }

    [
      "id: ",
      Integer.to_string(event.seq),
      "\nevent: ",
      to_string(event.kind),
      "\ndata: ",
      JSON.encode!(data),
      "\n\n"
    ]
  end

  defp iso8601(%DateTime{} = at), do: DateTime.to_iso8601(at)
  defp iso8601(%NaiveDateTime{} = at), do: NaiveDateTime.to_iso8601(at)
  defp iso8601(other), do: other

  defp last_event_id(conn) do
    with [value | _] <- get_req_header(conn, "last-event-id"),
         {seq, ""} when seq >= 0 <- Integer.parse(String.trim(value)) do
      seq
    else
      _absent -> 0
    end
  end
end
