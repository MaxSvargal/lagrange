defmodule Lagrange.Platform.TestSupport.AdminOperators do
  @moduledoc """
  The operator fixtures every grader in this change shares.

  An operator is made the way a deployment makes one: the
  `mix lagrange.operators.create` task, whose printed link is followed with the
  `:enroll` action. There is no seeded row and no `hashed_password` set by
  hand. A fixture that wrote one would keep passing after the real path
  broke.

  The password flag (`config :lagrange_kernel, :operator_password_auth?`) is global, so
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
    LagrangeTestKit.Config.with_config(:lagrange_kernel, operator_password_auth?: on?)
  end

  @doc "Runs an operator mix task in this process; returns `{info, error}` lines."
  def run_task(task, args) do
    previous = Process.get(LagrangeTestKit.Shell)
    LagrangeTestKit.Shell.capture()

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
      if !previous, do: Process.delete(LagrangeTestKit.Shell)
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
    {info, error, exit} = run_task(Mix.Tasks.Lagrange.Operators.Create, [email])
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
  secret the enrollment form generated, as the browser does. Without a code it
  enrolls through `enroll_spending_previous_step/2`.
  """
  def enroll(operator, token, password \\ @password, totp_code \\ nil) do
    params = %{token: token, password: password, totp_secret: secret_for(operator.email)}

    if totp_code,
      do:
        operator
        |> Ash.Changeset.for_update(:enroll, Map.put(params, :totp_code, totp_code))
        |> Ash.update(),
      else: enroll_spending_previous_step(operator, params)
  end

  @doc """
  Runs `:enroll` with `params` and the current step's code, which a step
  boundary passed meanwhile leaves valid, then records the step before it as
  spent, leaving the current and next for sign-in.
  """
  def enroll_spending_previous_step(operator, params) do
    step = Lagrange.Operators.Totp.step()
    code = NimbleTOTP.verification_code(params.totp_secret, time: step * 30)

    with {:ok, enrolled} <-
           operator
           |> Ash.Changeset.for_update(:enroll, Map.put(params, :totp_code, code))
           |> Ash.update() do
      Lagrange.Platform.TestRepo.query!(
        "UPDATE operators SET totp_last_step = $1 WHERE id = $2",
        [step - 1, Ecto.UUID.dump!(enrolled.id)]
      )

      {:ok, %{enrolled | totp_last_step: step - 1}}
    end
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
    strategy = AshAuthentication.Info.strategy!(Lagrange.Operators.Operator, :password)

    AshAuthentication.Strategy.action(strategy, :sign_in, %{
      "email" => to_string(email),
      "password" => password,
      "totp_code" => totp_code
    })
  end

  def disable!(email) do
    {_info, error, exit} = run_task(Mix.Tasks.Lagrange.Operators.Disable, [to_string(email)])
    assert exit == :ok, "disable exited #{inspect(exit)}: #{inspect(error)}"
    load!(email)
  end

  def enable!(email) do
    {info, error, exit} = run_task(Mix.Tasks.Lagrange.Operators.Enable, [to_string(email)])
    assert exit == :ok, "enable exited #{inspect(exit)}: #{inspect(error)}"
    {load!(email), Enum.join(info, "\n")}
  end

  def load!(email) do
    Lagrange.Operators.Operator
    |> Ash.Query.filter(email == ^to_string(email))
    |> Ash.read_one!(authorize?: false)
  end

  @doc "The audit events naming `operator`, oldest first."
  def audit_of(operator_id) do
    Lagrange.Operators.AuditEvent
    |> Ash.Query.filter(operator_id == ^operator_id)
    |> Ash.Query.sort(inserted_at: :asc)
    |> Ash.read!(authorize?: false)
  end
end
