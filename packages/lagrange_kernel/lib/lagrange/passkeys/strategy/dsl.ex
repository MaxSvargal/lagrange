defmodule Lagrange.Passkeys.Strategy.Dsl do
  @moduledoc "The `passkey` strategy's DSL entity."
  @moduledoc tier: :internal

  @spec dsl :: AshAuthentication.Strategy.Custom.entity()
  def dsl do
    %Spark.Dsl.Entity{
      name: :passkey,
      describe: "Sign in with a passkey through WebAuthn conditional mediation.",
      args: [{:optional, :name, :passkey}],
      hide: [:name],
      target: Lagrange.Passkeys.Strategy,
      no_depend_modules: [:passkey_resource, :challenge_resource],
      schema: [
        name: [type: :atom, required: true, doc: "Uniquely identifies the strategy."],
        relying_party: [
          type: {:in, [:studio, :admin]},
          default: :studio,
          doc: "Which app's base URL is the relying party."
        ],
        user_verification: [
          type: {:in, [:preferred, :required]},
          default: :preferred,
          doc: "The WebAuthn user verification requirement."
        ],
        passkey_resource: [type: :atom, required: true, doc: "The passkey resource."],
        challenge_resource: [type: :atom, required: true, doc: "The challenge resource."],
        sign_in_action_name: [
          type: :atom,
          doc: "The sign-in read. Defaults to `sign_in_with_<name>`."
        ]
      ]
    }
  end
end
