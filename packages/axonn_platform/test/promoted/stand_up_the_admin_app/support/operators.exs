defmodule Axonn.Promoted.StandUpTheAdminApp.StandUpAdmin.Operators do
  @moduledoc """
  The operator fixtures every grader in this change shares.

  An operator is made the way a deployment makes one: the
  `mix axonn.operators.create` task, whose printed link is followed with the
  `:enroll` action. There is no seeded row and no `hashed_password` set by
  hand. A fixture that wrote one would keep passing after the real path
  broke.

  The password flag (`config :axonn, :operator_password_auth?`) is global, so
  every module that uses this is `async: false`.

  ## TOTP codes

  Each operator's secret is derived from its email (`secret_for/1`), so a
  grader can compute any code without the enrollment form. Codes are single
  use: enrollment spends the previous step's code (offset -1), and
  `next_code/1` hands out the current step, then the next one, per email and
  per test process. The server accepts the previous, current and next step,
  so these three are valid and ordered. A grader that needs a
  specific code passes it to `sign_in/3`.
  """

  import ExUnit.Assertions

  require Ash.Query

  @password "operator-horse-battery-staple"

  def password, do: @password

  def unique_email, do: "operator-#{System.unique_integer([:positive])}@example.test"

  @doc "Sets the password flag for the rest of the test, restoring it after."
  def password_auth(on?) do
    previous = Application.get_env(:axonn, :operator_password_auth?)
    Application.put_env(:axonn, :operator_password_auth?, on?)

    ExUnit.Callbacks.on_exit(fn ->
      Application.put_env(:axonn, :operator_password_auth?, previous)
    end)
  end

  @doc "Runs an operator mix task in this process; returns `{info, error}` lines."
  def run_task(task, args) do
    previous = Process.get(Axonn.TestKit.Shell)
    Axonn.TestKit.Shell.capture()

    try do
      exit_reason =
        try do
          task.run(args)
          :ok
        catch
          :exit, reason -> reason
        end

      {lines(:info), lines(:error), exit_reason}
    after
      if !previous, do: Process.delete(Axonn.TestKit.Shell)
    end
  end

  defp lines(kind) do
    receive do
      {:mix_shell, ^kind, [line]} -> [line | lines(kind)]
    after
      0 -> []
    end
  end

  @doc "Creates an operator through the task; returns `{operator, output, link}`."
  def create!(email \\ unique_email()) do
    {info, error, exit} = run_task(Mix.Tasks.Axonn.Operators.Create, [email])
    assert exit == :ok, "create exited #{inspect(exit)}: #{inspect(error)}"

    output = Enum.join(info, "\n")
    links = Regex.scan(~r{https?://[^\s"'<>]+}, output) |> List.flatten()
    assert [link] = links, "expected exactly one link in: #{output}"

    {load!(email), output, link}
  end

  @doc "The single-use token a printed enrollment link carries."
  def token_from(link) do
    uri = URI.parse(link)

    case URI.decode_query(uri.query || "") do
      %{"token" => token} -> token
      _none -> uri.path |> String.split("/", trim: true) |> List.last()
    end
  end

  @doc "The 20-byte TOTP secret the graders enroll `email` with."
  def secret_for(email), do: :crypto.hash(:sha, "contract totp " <> to_string(email))

  @doc "The code for `email` at `offset` 30-second steps from now."
  def code(email, offset \\ 0) do
    NimbleTOTP.verification_code(secret_for(email),
      time: System.os_time(:second) + offset * 30
    )
  end

  @doc "A code not yet spent by this process for `email`: the current step, then the next."
  def next_code(email) do
    key = {__MODULE__, :offset, to_string(email)}
    offset = Process.get(key, 0)
    Process.put(key, offset + 1)
    code(email, offset)
  end

  @doc """
  Follows an enrollment link's token with a password and a TOTP code for the
  secret the enrollment form generated, as the browser does. The code defaults to the
  previous step's, leaving the current and next for sign-in.
  """
  def enroll(operator, token, password \\ @password, totp_code \\ nil) do
    totp_code = totp_code || code(operator.email, -1)

    operator
    |> Ash.Changeset.for_update(:enroll, %{
      token: token,
      password: password,
      totp_secret: secret_for(operator.email),
      totp_code: totp_code
    })
    |> Ash.update()
  end

  @doc "An enrolled, enabled operator and its password, with password auth on."
  def enrolled!(email \\ unique_email()) do
    {operator, _output, link} = create!(email)
    assert {:ok, operator} = enroll(operator, token_from(link))
    {operator, @password}
  end

  @doc "Signs in through the operator's password strategy, with a TOTP code."
  def sign_in(email, password \\ @password, totp_code \\ :next) do
    totp_code = if totp_code == :next, do: next_code(email), else: totp_code
    strategy = AshAuthentication.Info.strategy!(Axonn.Operators.Operator, :password)

    AshAuthentication.Strategy.action(strategy, :sign_in, %{
      "email" => to_string(email),
      "password" => password,
      "totp_code" => totp_code
    })
  end

  def disable!(email) do
    {_info, error, exit} = run_task(Mix.Tasks.Axonn.Operators.Disable, [to_string(email)])
    assert exit == :ok, "disable exited #{inspect(exit)}: #{inspect(error)}"
    load!(email)
  end

  def enable!(email) do
    {info, error, exit} = run_task(Mix.Tasks.Axonn.Operators.Enable, [to_string(email)])
    assert exit == :ok, "enable exited #{inspect(exit)}: #{inspect(error)}"
    {load!(email), Enum.join(info, "\n")}
  end

  def load!(email) do
    Axonn.Operators.Operator
    |> Ash.Query.filter(email == ^to_string(email))
    |> Ash.read_one!(authorize?: false)
  end

  @doc "The audit events naming `operator`, oldest first."
  def audit_of(operator_id) do
    Axonn.Operators.AuditEvent
    |> Ash.Query.filter(operator_id == ^operator_id)
    |> Ash.Query.sort(inserted_at: :asc)
    |> Ash.read!(authorize?: false)
  end
end
