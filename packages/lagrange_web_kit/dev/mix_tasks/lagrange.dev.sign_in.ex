defmodule Mix.Tasks.Lagrange.Dev.SignIn do
  use Boundary, classify_to: LagrangeWeb
  @shortdoc "Prints a one-time link that signs a browser into the studio"

  @moduledoc """
  Prints a link that signs a browser into the studio without a password, so an
  agent can open signed-in pages (`testing/FR-087`):

      mix lagrange.dev.sign_in [--email agent@example.test] [--url http://localhost:4000]

  The account is created and confirmed when absent, with a password nobody is
  told. The link is the password strategy's `sign_in_with_token` route
  carrying a `sign_in` token that expires in five minutes and is spent on
  first use. `--url` is the origin the browser opens, since the session cookie
  belongs to it; it defaults to `:identity_base_url`.

  Compiled in `:dev` and `:test` only.
  """
  use Mix.Task

  alias Lagrange.Accounts.User

  @requirements ["lagrange.headless", "app.start"]

  @default_email "agent@example.test"
  @lifetime {5, :minutes}

  @impl Mix.Task
  def run(args) do
    {opts, _rest} = OptionParser.parse!(args, strict: [email: :string, url: :string])
    Mix.shell().info(url(opts))
  end

  @doc "The sign-in link for the `:email` account, created when absent."
  @spec url(keyword()) :: String.t()
  def url(opts \\ []) do
    user = opts |> Keyword.get(:email, @default_email) |> account()

    {:ok, token, _claims} =
      AshAuthentication.Jwt.token_for_user(user, %{"purpose" => "sign_in"},
        purpose: :sign_in,
        token_lifetime: @lifetime
      )

    path = "/auth/user/password/sign_in_with_token?" <> URI.encode_query(token: token)

    case Keyword.fetch(opts, :url) do
      {:ok, origin} -> String.trim_trailing(origin, "/") <> path
      :error -> Lagrange.Accounts.IdentityUrl.absolute(path)
    end
  end

  # `authorize?: false`: there is no actor before the account exists.
  defp account(email) do
    user =
      case Lagrange.Accounts.get_user_by_email(email, authorize?: false) do
        {:ok, %User{} = user} -> user
        _absent -> register(email)
      end

    if user.confirmed_at,
      do: user,
      else: Ash.Seed.update!(user, %{confirmed_at: DateTime.utc_now()})
  end

  defp register(email) do
    password = Base.url_encode64(:crypto.strong_rand_bytes(24))

    User
    |> Ash.Changeset.for_create(
      :register_with_password,
      %{email: email, password: password, password_confirmation: password},
      authorize?: false
    )
    |> Ash.create!()
  end
end
