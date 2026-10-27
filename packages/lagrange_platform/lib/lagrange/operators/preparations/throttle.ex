defmodule Lagrange.Operators.Preparations.Throttle do
  @moduledoc """
  Counts failed operator sign-ins and locks the operator at the fifth
  (`operators/FR-007`).

  The lock itself is the action's filter: a locked operator matches no row,
  so it is refused like an unknown email. This preparation runs after the
  transaction. On a refusal it writes `sign_in_failed` and counts one failure
  with `Lagrange.Operators.Lockout`, the counter a wrong step-up code shares. An
  unknown email is logged, not audited.

  A passkey sign-in names its operator by the stored credential
  (`passkey_owner` in the context), never by a claim in the assertion; one
  that names nobody touches no row. Its entries carry `method: "passkey"`,
  and an admitted passkey writes `sign_in` and clears the count.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Preparation

  require Ash.Query
  require Logger

  alias Lagrange.Operators.{Lockout, Operator, OwnActs}

  @impl true
  def prepare(query, _opts, _context) do
    Ash.Query.after_transaction(query, fn
      query, {:error, _error} = result ->
        register_failure(subject(query), query.context)
        result

      %{context: %{passkey_owner: owner_id}} = query, {:ok, [_operator]} = result
      when is_binary(owner_id) ->
        register_passkey_sign_in(owner_id, query.context)
        result

      _query, result ->
        result
    end)
  end

  defp subject(%{context: %{passkey_owner: owner_id}}) when is_binary(owner_id),
    do: {:id, owner_id}

  defp subject(%{context: %{passkey_owner: nil}}), do: :nobody

  defp subject(query) do
    case Ash.Query.get_argument(query, :email) do
      nil -> :nobody
      email -> {:email, email}
    end
  end

  defp register_failure(:nobody, context) do
    if Map.has_key?(context, :passkey_owner),
      do: Logger.info("operator passkey sign-in refused for a credential no operator holds")

    :ok
  end

  defp register_failure({:id, operator_id}, context) do
    context = Map.put(context, :sign_in_method, :passkey)
    OwnActs.record(operator_id, "sign_in_failed", context)
    Lockout.register_failure(operator_id, context)
  end

  defp register_failure({:email, email}, context) do
    case Lagrange.Operators.get_operator_by_email(email, authorize?: false) do
      {:ok, operator} ->
        OwnActs.record(operator.id, "sign_in_failed", context)
        Lockout.register_failure(operator.id, context)

      {:error, _not_found} ->
        Logger.info("operator sign-in refused for an unknown email")
    end
  end

  defp register_passkey_sign_in(operator_id, context) do
    OwnActs.record(operator_id, "sign_in", Map.put(context, :sign_in_method, :passkey))

    Operator
    |> Ash.Query.filter(id == ^operator_id and failed_sign_ins > 0)
    |> Ash.bulk_update(:register_sign_in, %{},
      strategy: [:atomic],
      authorize?: false,
      return_errors?: true
    )
  end
end
