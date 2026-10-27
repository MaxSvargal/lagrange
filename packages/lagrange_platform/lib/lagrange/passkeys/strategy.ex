defmodule Lagrange.Passkeys.Strategy do
  @moduledoc """
  The `passkey` ash_authentication strategy: a `GET options` phase
  that issues a sign-in challenge and a `POST sign_in` phase that runs the
  resource's passkey sign-in read (`accounts/FR-028`, `operators/FR-014`).
  """

  defstruct name: :passkey,
            resource: nil,
            relying_party: :studio,
            user_verification: :preferred,
            passkey_resource: nil,
            challenge_resource: nil,
            sign_in_action_name: nil,
            strategy_module: __MODULE__,
            __spark_metadata__: nil

  @type t :: %__MODULE__{
          name: atom(),
          resource: module(),
          relying_party: Lagrange.Passkeys.kind(),
          user_verification: :preferred | :required,
          passkey_resource: module(),
          challenge_resource: module(),
          sign_in_action_name: atom(),
          strategy_module: module(),
          __spark_metadata__: Spark.Dsl.Entity.spark_meta()
        }

  use AshAuthentication.Strategy.Custom, entity: Lagrange.Passkeys.Strategy.Dsl.dsl()

  defdelegate transform(strategy, dsl_state), to: Lagrange.Passkeys.Strategy.Transformer

  @doc "The resource attribute on `strategy`'s passkey resource that names its owner."
  @spec owner_field(t()) :: atom()
  def owner_field(strategy) do
    strategy.passkey_resource
    |> Ash.Resource.Info.relationships()
    |> Enum.find(&(&1.type == :belongs_to and &1.destination == strategy.resource))
    |> Map.fetch!(:source_attribute)
  end

  @doc "The WebAuthn `userVerification` value of `strategy`."
  @spec user_verification(t()) :: String.t()
  def user_verification(strategy), do: Atom.to_string(strategy.user_verification)
end
