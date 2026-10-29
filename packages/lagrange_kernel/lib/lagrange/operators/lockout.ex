defmodule Lagrange.Operators.Lockout do
  @moduledoc """
  One counter for every guess at an operator's second factor: a failed
  sign-in and a wrong
  step-up code each count one, and the fifth in a row locks the operator for
  15 minutes.

  The count is `Operator`'s `:register_failed_sign_in`, a single atomic
  statement filtered on the operator not being locked, so concurrent
  failures neither lose a count nor lock twice. A row the filter does not
  match is already locked.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Operators.{Operator, OwnActs}

  @doc """
  Counts one failure for `operator_id`: `:counted`, `:locked` when this
  failure set the lock, which writes the `locked` audit entry, or
  `:already_locked`, when nothing was counted.
  """
  @spec register_failure(Ash.UUID.t(), map()) :: :counted | :locked | :already_locked
  def register_failure(operator_id, context \\ %{}) do
    Operator
    |> Ash.Query.filter(id == ^operator_id and (is_nil(locked_until) or locked_until <= now()))
    |> Ash.bulk_update(:register_failed_sign_in, %{},
      strategy: [:atomic],
      authorize?: false,
      return_records?: true,
      return_errors?: true
    )
    |> case do
      %Ash.BulkResult{status: :success, records: [%{locked_until: %DateTime{} = until}]} ->
        if DateTime.after?(until, DateTime.utc_now()) do
          OwnActs.record(operator_id, "locked", context)
          :locked
        else
          :counted
        end

      %Ash.BulkResult{status: :success, records: [_counted]} ->
        :counted

      _no_row ->
        :already_locked
    end
  end
end
