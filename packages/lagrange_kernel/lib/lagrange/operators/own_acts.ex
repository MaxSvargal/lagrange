defmodule Lagrange.Operators.OwnActs do
  @moduledoc """
  Audit entries for what happens to an operator itself: created, enrolled,
  disabled, enabled, signed in, refused, locked.

  The admin's sign-in passes the request's IP and user agent in the action
  context as `operator_request: %{ip: ..., user_agent: ...}`; a release
  command passes none. A sign-in by another way than the password passes
  `sign_in_method`, written as `method`.
  """
  @moduledoc tier: :internal

  require Logger

  alias Lagrange.Operators.AuditEvent

  @doc "Appends one entry naming `operator_id` as both actor and target."
  @spec record(Ash.UUID.t(), String.t(), map()) :: {:ok, AuditEvent.t()} | {:error, term()}
  def record(operator_id, action, context \\ %{}) do
    Lagrange.Operators.record_audit_event(
      %{
        operator_id: operator_id,
        action: action,
        target_type: "operator",
        target_id: to_string(operator_id),
        metadata: request_metadata(context)
      },
      authorize?: false
    )
  end

  @doc "Records that one of the operator's passkeys presented a regressed signature counter."
  @spec passkey_regressed(Lagrange.Operators.Passkey.t()) :: :ok
  def passkey_regressed(%{operator_id: operator_id}) do
    case record(operator_id, "passkey_counter_regressed", %{sign_in_method: :passkey}) do
      {:ok, _entry} ->
        :ok

      {:error, error} ->
        Logger.warning("passkey counter regression not audited: #{inspect(error)}")
    end
  end

  defp request_metadata(context) do
    request =
      case context do
        %{operator_request: %{} = request} -> Map.take(request, [:ip, :user_agent])
        _none -> %{}
      end

    case context do
      %{sign_in_method: method} -> Map.put(request, :method, to_string(method))
      _none -> request
    end
  end
end
