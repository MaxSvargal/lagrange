defmodule Lagrange.Operators.Preparations.VerifyTotp do
  @moduledoc """
  The second factor of an operator's sign-in.

  Runs after the library's `SignInPreparation`, whose hook refuses a wrong
  password first, so a wrong password never spends a code. That hook also
  mints the session token; when the code is refused, this one revokes it, and
  the caller gets the same `AuthenticationFailed` as for a wrong password.

  The code is checked and its step spent by `Lagrange.Operators.SecondFactor`.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Preparation

  alias AshAuthentication.Errors.AuthenticationFailed
  alias AshAuthentication.TokenResource
  alias Lagrange.Operators.{Operator, OwnActs, SecondFactor, Token}

  @impl true
  def prepare(query, _opts, _context) do
    query = Ash.Query.ensure_selected(query, [:totp_secret, :totp_last_step])

    # Appended by hand so it runs after the password hook:
    # `Ash.Query.after_action/2` prepends a read's hooks unless
    # `:read_action_after_action_hooks_in_order?` is set.
    %{query | after_action: query.after_action ++ [&check/2]}
  end

  defp check(query, [operator]) do
    case verify(query, operator) do
      {:ok, operator} ->
        {:ok, [operator]}

      :error ->
        revoke_minted(operator)
        refuse(query)
    end
  end

  defp check(_query, results), do: {:ok, results}

  defp verify(query, operator) do
    code = Ash.Query.get_argument(query, :totp_code)

    with {:ok, operator} <- SecondFactor.accept(operator, code),
         {:ok, _event} <- OwnActs.record(operator.id, "sign_in", query.context) do
      {:ok, operator}
    else
      _refused -> :error
    end
  end

  defp revoke_minted(%{__metadata__: %{token: token}}) when is_binary(token),
    do: TokenResource.Actions.revoke(Token, token, authorize?: false)

  defp revoke_minted(_operator), do: :ok

  defp refuse(query) do
    {:error,
     AuthenticationFailed.exception(
       strategy: AshAuthentication.Info.strategy!(Operator, :password),
       query: query,
       caused_by: %{
         module: __MODULE__,
         action: :sign_in,
         message: "second factor is not valid"
       }
     )}
  end
end
