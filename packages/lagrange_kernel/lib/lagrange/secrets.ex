defmodule Lagrange.Secrets do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  Supplies AshAuthentication's token signing secrets: the configured secret
  for users, and a key derived from it for operators.
  """
  use AshAuthentication.Secret

  def secret_for(
        [:authentication, :tokens, :signing_secret],
        Lagrange.Accounts.User,
        _opts,
        _context
      ) do
    Lagrange.Config.fetch_env(:lagrange_platform, :token_signing_secret)
  end

  # Derived from the same configured secret under its own salt, so a
  # customer's token never verifies as an operator's.
  def secret_for(
        [:authentication, :tokens, :signing_secret],
        Lagrange.Operators.Operator,
        _opts,
        _context
      ) do
    with {:ok, base} <- Lagrange.Config.fetch_env(:lagrange_platform, :token_signing_secret) do
      {:ok, base |> Plug.Crypto.KeyGenerator.generate("operator tokens") |> Base.encode64()}
    end
  end
end
