Code.require_file("passkeys.exs", __DIR__)

defmodule Axonn.Promoted.SignInWithPasskeys.Operators do
  @moduledoc """
  Operators made the way a deployment makes them: `Axonn.Operators.Commands`
  prints the enrollment link, and the link's token is spent by `:enroll` (a
  password and TOTP) or `:enroll_with_passkey`. The password
  flag is global, so every module that uses this is `async: false`.

  TOTP secrets are derived from the email, so a grader computes codes
  without the enrollment form.
  """

  import ExUnit.Assertions

  require Ash.Query

  alias Axonn.Promoted.SignInWithPasskeys.Passkeys

  @password "operator-horse-battery-staple"

  def password, do: @password

  def unique_email, do: "pk-operator-#{System.unique_integer([:positive])}@example.test"

  @doc "Sets the password flag for the rest of the test."
  def password_auth(on?) do
    previous = Application.get_env(:axonn, :operator_password_auth?)
    Application.put_env(:axonn, :operator_password_auth?, on?)

    ExUnit.Callbacks.on_exit(fn ->
      Application.put_env(:axonn, :operator_password_auth?, previous)
    end)
  end

  @doc "Creates an operator through the create command; returns `{operator, token}`."
  def create!(email \\ unique_email()) do
    assert {:ok, line} = Axonn.Operators.Commands.create(email)
    assert [link] = Regex.run(~r{https?://\S+}, line)
    {load!(email), token_from(link)}
  end

  def token_from(link) do
    %{"token" => token} = link |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query()
    token
  end

  def secret_for(email), do: :crypto.hash(:sha, "passkey contract totp " <> to_string(email))

  def code(email, offset \\ 0) do
    NimbleTOTP.verification_code(secret_for(email), time: System.os_time(:second) + offset * 30)
  end

  @doc "Enrolls with a password and TOTP, spending the previous step's code."
  def enroll(operator, token) do
    operator
    |> Ash.Changeset.for_update(:enroll, %{
      token: token,
      password: @password,
      totp_secret: secret_for(operator.email),
      totp_code: code(operator.email, -1)
    })
    |> Ash.update()
  end

  @doc "An operator enrolled with a password and TOTP. Needs the flag on."
  def password_enrolled!(email \\ unique_email()) do
    {operator, token} = create!(email)
    assert {:ok, _operator} = enroll(operator, token)
    load!(email)
  end

  @doc "Runs `:enroll_with_passkey` for `token` with `soft`; returns the result."
  def enroll_with_passkey(operator, token, soft, opts \\ []) do
    challenge = Passkeys.issue!(:operator, :register, operator.id)
    response = Passkeys.attestation(:operator, soft, challenge.challenge, opts)

    operator
    |> Ash.Changeset.for_update(:enroll_with_passkey, %{
      token: token,
      challenge_id: challenge.id,
      response: response
    })
    |> Ash.update()
  end

  @doc "An operator enrolled with a passkey only; returns `{operator, soft}`."
  def passkey_enrolled!(email \\ unique_email()) do
    {operator, token} = create!(email)
    soft = Passkeys.authenticator(operator.id)
    assert {:ok, _operator} = enroll_with_passkey(operator, token, soft)
    {load!(email), soft}
  end

  @doc "Signs in through the password strategy with a password and a code."
  def password_sign_in(email, password \\ @password, totp_code \\ nil) do
    strategy = AshAuthentication.Info.strategy!(Axonn.Operators.Operator, :password)

    AshAuthentication.Strategy.action(strategy, :sign_in, %{
      "email" => to_string(email),
      "password" => password,
      "totp_code" => totp_code || code(email)
    })
  end

  @doc "`operator` as a step-up `minutes_ago` minutes old leaves it."
  def stepped_up(operator, minutes_ago \\ 0) do
    at = DateTime.add(DateTime.utc_now(), -minutes_ago * 60, :second)
    Ash.Resource.put_metadata(operator, :stepped_up_at, at)
  end

  def disable!(email) do
    assert {:ok, _line} = Axonn.Operators.Commands.disable(to_string(email))
    load!(email)
  end

  def load!(email) do
    Axonn.Operators.Operator
    |> Ash.Query.filter(email == ^to_string(email))
    |> Ash.read_one!(authorize?: false)
  end

  @doc "Audit entries naming `operator_id`, oldest first."
  def audit_of(operator_id) do
    Axonn.Operators.AuditEvent
    |> Ash.Query.filter(operator_id == ^operator_id)
    |> Ash.Query.sort(inserted_at: :asc)
    |> Ash.read!(authorize?: false)
  end

  @doc "True when an audit entry says it was a passkey attempt."
  def passkey_entry?(%{metadata: metadata}) when is_map(metadata) do
    to_string(metadata["method"] || metadata[:method]) == "passkey"
  end

  def passkey_entry?(_event), do: false

  @doc "Moves an operator's lock into the past, as fifteen minutes would."
  def expire_lock!(operator) do
    Axonn.Platform.TestRepo.query!(
      "UPDATE operators SET locked_until = now() - interval '1 second' WHERE id = $1",
      [Ecto.UUID.dump!(operator.id)]
    )
  end
end
