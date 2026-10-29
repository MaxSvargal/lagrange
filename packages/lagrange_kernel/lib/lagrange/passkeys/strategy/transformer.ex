defmodule Lagrange.Passkeys.Strategy.Transformer do
  @moduledoc "Completes a `passkey` strategy and requires its sign-in read."
  @moduledoc tier: :internal

  import AshAuthentication.Strategy.Custom.Helpers
  import AshAuthentication.Validations, only: [persisted_option: 2]
  import AshAuthentication.Validations.Action

  alias Spark.Dsl.Transformer

  @doc false
  # sobelow_skip ["DOS.BinToAtom"]
  def transform(strategy, dsl_state) do
    strategy = %{
      strategy
      | sign_in_action_name: :"sign_in_with_#{strategy.name}",
        user_verification: if(strategy.relying_party == :admin, do: :required, else: :preferred)
    }

    with {:ok, _action} <- validate_action_exists(dsl_state, strategy.sign_in_action_name),
         {:ok, resource} <- persisted_option(dsl_state, :module) do
      strategy = %{strategy | resource: resource}

      dsl_state =
        dsl_state
        |> Transformer.replace_entity(
          ~w[authentication strategies]a,
          strategy,
          &(AshAuthentication.Strategy.name(&1) == strategy.name)
        )
        |> then(&register_strategy_actions([strategy.sign_in_action_name], &1, strategy))

      {:ok, dsl_state}
    end
  end
end
