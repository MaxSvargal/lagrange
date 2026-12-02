defmodule LagrangeAdminWeb.OperatorEnrollment do
  @moduledoc """
  An enrolled operator, made the way a deployment makes one: the create
  command's link, spent by `:enroll`. Its TOTP secret is fixed here so a test
  can compute codes. Needs `config :lagrange_kernel, :operator_password_auth?` on.
  The `operator` context name (`testing/FR-024`) resolves here.
  """
  use Boundary, top_level?: true

  alias Lagrange.Operators.Commands

  @password "a long enough operator password"

  def password, do: @password

  def enrolled_operator(email \\ "operator-#{System.unique_integer([:positive])}@example.test") do
    {:ok, line} = Commands.create(email)
    [link] = Regex.run(~r{https?://\S+}, line)
    %{"token" => token} = link |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query()
    {:ok, operator} = Lagrange.Operators.get_operator_by_email(email, authorize?: false)
    secret = secret_for(email)

    {:ok, operator} =
      operator
      |> Ash.Changeset.for_update(:enroll, %{
        token: token,
        password: @password,
        totp_secret: secret,
        totp_code: code(email, -1)
      })
      |> Ash.update()

    operator
  end

  @doc false
  def context_operator(_context, _option), do: enrolled_operator()

  def secret_for(email), do: :crypto.hash(:sha, "admin fixture totp " <> to_string(email))

  def code(email, offset \\ 0),
    do:
      NimbleTOTP.verification_code(secret_for(email), time: System.os_time(:second) + offset * 30)
end
