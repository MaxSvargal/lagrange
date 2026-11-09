defmodule LagrangeWeb.Api.GateAnswerController do
  @moduledoc """
  `POST /api/v1/gates/:id/:action` answers an open gate through
  `Gate.:answer` (`api/FR-005`). `decide` takes `decision`; any other
  action is one the gate declares and takes `inputs`. A value that is not
  an object is a 422 pointing at it, and the gate stays open.
  """
  @moduledoc tier: :public
  use LagrangeWeb, :controller

  alias Lagrange.Engine
  alias Lagrange.Engine.Gate.InvalidAnswer
  alias Lagrange.Engine.Gates
  alias LagrangeWeb.Api.Errors

  def create(conn, %{"id" => gate_id, "action" => action}) do
    scope = conn.assigns.scope
    attributes = get_in(conn.body_params, ["data", "attributes"]) || %{}

    with {:ok, decision} <- decision(action, attributes),
         {:ok, gate} <- visible(gate_id, scope),
         {:ok, decision} <- declared(gate, action, decision, scope),
         {:ok, gate} <- Engine.answer_gate(gate, decision, scope: scope) do
      conn
      |> put_resp_content_type(Errors.media_type(), nil)
      |> send_resp(200, JSON.encode!(document(gate)))
    else
      {:refuse, status, errors} -> Errors.send_errors(conn, status, errors)
      {:error, error} -> refused(conn, error)
    end
  end

  defp decision("decide", %{"decision" => %{} = decision}), do: {:ok, decision}
  defp decision("decide", _attributes), do: not_an_object("decision")
  defp decision(_action, %{"inputs" => %{} = inputs}), do: {:ok, inputs}
  defp decision(_action, %{"inputs" => _not_a_map}), do: not_an_object("inputs")
  defp decision(_action, _attributes), do: {:ok, %{}}

  defp not_an_object(field) do
    {:refuse, 422,
     [
       Errors.error(422,
         code: "invalid_attribute",
         detail: "`#{field}` must be an object.",
         source: %{"pointer" => "/data/attributes/#{field}"}
       )
     ]}
  end

  defp visible(gate_id, scope) do
    case Engine.get_gate(gate_id, scope: scope) do
      {:ok, gate} -> {:ok, gate}
      {:error, _not_visible} -> {:refuse, 404, [Errors.not_found()]}
    end
  end

  defp declared(_gate, "decide", decision, _scope), do: {:ok, decision}

  defp declared(gate, action, inputs, scope) do
    names =
      case Gates.ask(gate.id, scope: %{scope | context: Map.delete(scope.context, :api_grants)}) do
        {:ok, ask} -> Enum.map(ask.actions, &to_string(&1.name))
        {:error, _no_ask} -> []
      end

    if action in names do
      {:ok, Map.put(inputs, "action", action)}
    else
      {:refuse, 404,
       [
         Errors.error(404,
           code: "unknown_action",
           detail: "This gate is answered by #{Enum.join(["decide" | names], ", ")}.",
           source: %{"parameter" => "action"}
         )
       ]}
    end
  end

  defp refused(conn, %Ash.Error.Forbidden{}) do
    Errors.send_errors(conn, 403, [
      Errors.error(403,
        code: "forbidden",
        detail: "This token's grants do not include gates:write."
      )
    ])
  end

  defp refused(conn, %{errors: errors}) when is_list(errors) do
    case Enum.find_value(errors, &reason/1) do
      nil -> Errors.send_errors(conn, 422, Enum.map(errors, &invalid/1))
      reason -> refusal(conn, reason)
    end
  end

  defp refused(conn, reason), do: refusal(conn, reason)

  defp reason(%Lagrange.Engine.Port.AgentRuns.Refused{detail: reason}), do: reason
  defp reason(_other), do: nil

  defp invalid(%{field: field} = error) when is_atom(field) and not is_nil(field) do
    Errors.error(422,
      code: "invalid_attribute",
      detail: "#{field} #{Map.get(error, :message) || "is invalid"}",
      source: %{"pointer" => "/data/attributes/#{field}"}
    )
  end

  defp invalid(_error), do: Errors.error(422, detail: "The gate could not be answered.")

  defp refusal(conn, %InvalidAnswer{errors: errors}) do
    Errors.send_errors(
      conn,
      422,
      for {field, message} <- errors do
        Errors.error(422,
          code: "invalid_answer",
          detail: "#{field} #{message}",
          source: %{"pointer" => "/data/attributes/inputs/#{field}"}
        )
      end
    )
  end

  defp refusal(conn, {:gate_not_open, _id, state}) do
    Errors.send_errors(conn, 409, [
      Errors.error(409,
        code: "gate_not_open",
        detail: "The gate is #{state}; it takes no answer."
      )
    ])
  end

  defp refusal(conn, reason) do
    Errors.send_errors(conn, 422, [
      Errors.error(422, code: LagrangeWeb.Api.Refusal.code(reason), detail: inspect(reason))
    ])
  end

  defp document(gate) do
    run = gate.__metadata__[:run]

    %{
      "data" => %{
        "type" => "gate",
        "id" => gate.id,
        "attributes" => %{
          "kind" => to_string(gate.kind),
          "state" => to_string(gate.state),
          "decision" => gate.decision,
          "decided_at" => gate.decided_at && DateTime.to_iso8601(gate.decided_at)
        }
      },
      "meta" => %{"run" => run && %{"id" => run.id, "state" => to_string(run.state)}}
    }
  end
end
