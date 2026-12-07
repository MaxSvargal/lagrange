defmodule VisitorSignIn.Linking do
  @moduledoc """
  Which account an identity signs in to (`accounts/FR-101`). An identity
  already known by `{provider, subject}` signs in to its account. A new one
  joins an existing account only when its provider verified its email and
  that email equals a verified email of the account; otherwise it starts a
  new account, which its visitor may link to another while signed in.

  The application keeps accounts behind `VisitorSignIn.Linking`'s
  callbacks, passed as `{module, arg}`.
  """

  @type account :: term()

  @callback by_identity(arg :: term(), provider :: atom(), subject :: String.t()) ::
              {:ok, account()} | :error
  @callback by_verified_email(arg :: term(), email :: String.t()) :: {:ok, account()} | :error
  @callback create(arg :: term(), VisitorSignIn.identity()) :: {:ok, account()} | {:error, term()}
  @callback link(arg :: term(), account(), VisitorSignIn.identity()) ::
              {:ok, account()} | {:error, term()}

  @doc "The account `identity` signs in to, and whether it was `:known`, `:joined` or `:created`."
  @spec resolve(VisitorSignIn.identity(), {module(), term()}) ::
          {:ok, account(), :known | :joined | :created} | {:error, term()}
  def resolve(identity, {mod, arg}) do
    with :error <- known(identity, {mod, arg}),
         :error <- join(identity, {mod, arg}) do
      with {:ok, account} <- mod.create(arg, identity), do: {:ok, account, :created}
    end
  end

  @doc "Links `identity` to the signed-in `account`, unless it already belongs to another."
  @spec link(account(), VisitorSignIn.identity(), {module(), term()}) ::
          {:ok, account()} | {:error, :taken | term()}
  def link(account, identity, {mod, arg}) do
    case mod.by_identity(arg, identity.provider, identity.subject) do
      {:ok, ^account} -> {:ok, account}
      {:ok, _other} -> {:error, :taken}
      :error -> mod.link(arg, account, identity)
    end
  end

  @doc "An email as accounts compare it: trimmed and lower-case."
  @spec normalize(String.t()) :: String.t()
  def normalize(email), do: email |> String.trim() |> String.downcase()

  defp known(identity, {mod, arg}) do
    with {:ok, account} <- mod.by_identity(arg, identity.provider, identity.subject),
         do: {:ok, account, :known}
  end

  defp join(%{email_verified?: true, email: email} = identity, {mod, arg})
       when is_binary(email) do
    with {:ok, account} <- mod.by_verified_email(arg, normalize(email)),
         {:ok, account} <- mod.link(arg, account, identity) do
      {:ok, account, :joined}
    end
  end

  defp join(_unverified, _accounts), do: :error
end
