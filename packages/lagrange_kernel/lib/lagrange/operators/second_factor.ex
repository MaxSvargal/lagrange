defmodule Lagrange.Operators.SecondFactor do
  @moduledoc """
  Accepts an operator's TOTP code once: checks it against the stored secret
  and spends its step.

  The step is spent by a conditional single-statement update
  (`totp_last_step < step`), so of two racing uses of one code exactly one
  wins. A locked operator's code is refused here too, because the step-up has
  no read of its own. Sign-in (`Preparations.VerifyTotp`) and step-up
  (`Lagrange.Operators.confirm_second_factor/2`) both go through here.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Operators.{Operator, Totp}

  @doc "The operator with the code's step recorded, or `:error`."
  @spec accept(Operator.t(), String.t() | nil) :: {:ok, Operator.t()} | :error
  def accept(%Operator{} = operator, code) do
    with {:ok, secret} <- Totp.decrypt(operator.totp_secret),
         {:ok, step} <- Totp.verify(secret, code, operator.totp_last_step) do
      spend(operator, step)
    end
  end

  defp spend(operator, step) do
    Operator
    |> Ash.Query.filter(
      id == ^operator.id and (is_nil(totp_last_step) or totp_last_step < ^step) and
        (is_nil(locked_until) or locked_until <= now())
    )
    |> Ash.bulk_update(:register_sign_in, %{step: step},
      strategy: [:atomic],
      authorize?: false,
      return_records?: true,
      return_errors?: true
    )
    |> case do
      %Ash.BulkResult{status: :success, records: [spent]} ->
        {:ok,
         %{
           operator
           | totp_last_step: spent.totp_last_step,
             failed_sign_ins: spent.failed_sign_ins,
             locked_until: spent.locked_until
         }}

      _spent_elsewhere ->
        :error
    end
  end
end
