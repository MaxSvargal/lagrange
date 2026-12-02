if Mix.env() == :test do
  defmodule Lagrange.Platform.TestSupport do
    use Boundary,
      top_level?: true,
      deps: [
        Lagrange.Accounts,
        Lagrange.Http,
        Lagrange.Integrations,
        Lagrange.Operators,
        Lagrange.Outbox,
        Lagrange.Passkeys,
        Lagrange.Platform.TestRepo,
        Lagrange.Tenancy,
        Lagrange.Test.SoftAuthenticator,
        Lagrange.TestKit.Context
      ]

    @moduledoc false
  end
end
