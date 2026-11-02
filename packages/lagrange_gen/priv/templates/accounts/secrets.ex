defmodule MyApp.Accounts.Secrets do
  @moduledoc """
  The key session tokens are signed with: `TOKEN_SIGNING_SECRET` when it
  is set, otherwise one derived from the endpoint's `secret_key_base`.
  """

  use AshAuthentication.Secret

  def secret_for(
        [:authentication, :tokens, :signing_secret],
        MyApp.Accounts.User,
        _opts,
        _context
      ) do
    case Application.get_env(:my_app, :token_signing_secret) do
      secret when is_binary(secret) and byte_size(secret) >= 32 ->
        {:ok, secret}

      _unset ->
        base = MyAppWeb.Endpoint.config(:secret_key_base)
        {:ok, Base.encode64(Plug.Crypto.KeyGenerator.generate(base, "account tokens"))}
    end
  end
end
