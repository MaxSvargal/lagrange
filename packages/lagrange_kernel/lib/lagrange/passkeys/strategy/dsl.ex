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
      examples: [
        """
        passkey do
          passkey_resource MyApp.Accounts.Passkey
          challenge_resource MyApp.Accounts.PasskeyChallenge
        end
        """
      ],
      target: Lagrange.Passkeys.Strategy,
      no_depend_modules: [:passkey_resource, :challenge_resource],
      schema: [
        name: [type: :atom, required: true, doc: "Uniquely identifies the strategy."],
        relying_party: [
          type: {:in, [:studio, :admin]},
          default: :studio,
          doc: "Which app's base URL is the relying party; `:admin` requires user verification."
        ],
        passkey_resource: [type: :atom, required: true, doc: "The passkey resource."],
        challenge_resource: [type: :atom, required: true, doc: "The challenge resource."]
      ]
    }
  end
end
