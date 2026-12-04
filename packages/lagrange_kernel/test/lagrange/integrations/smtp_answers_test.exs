defmodule Lagrange.Integrations.SmtpAnswersTest do
  @moduledoc "`Lagrange.Mailer.Smtp.verdict/1` over gen_smtp answers (`platform/FR-308`)."
  use ExUnit.Case, async: true

  alias Lagrange.Integrations.{Failure, Receipt}
  alias Lagrange.Mailer.Smtp

  @host ~c"smtp.example.test"

  @tag scenario: "platform/FR-308/S1"
  test "four answers: accepted, a login refusal, a permanent and a transient failure" do
    answers = [
      {:ok, "250 2.0.0 queued as 7F3\r\n"},
      {:error,
       {:send, {:permanent_failure, @host, "535 5.7.8 Authentication credentials invalid\r\n"}}},
      {:error, {:send, {:permanent_failure, @host, "550 5.1.1 no such user\r\n"}}},
      {:error, {:send, {:temporary_failure, @host, "451 4.3.0 try later\r\n"}}}
    ]

    assert [accepted, login, permanent, transient] = Enum.map(answers, &Smtp.verdict/1)

    assert {:ok, %Receipt{external_id: "queued as 7F3", status: :accepted}} = accepted

    assert {:error, %Failure{permanent?: true, needs_person?: true, reason: "535 " <> _}} = login

    assert {:error, %Failure{permanent?: true, needs_person?: false, reason: reason}} = permanent
    assert reason =~ "550"
    assert reason =~ "no such user"

    assert {:error, %Failure{permanent?: false, needs_person?: false, reason: "451 " <> _}} =
             transient
  end

  @tag scenario: "platform/FR-308/S1"
  @tag subject: "platform/FR-308/S1/refused-missing-dropped-and-timed-out-logins"
  test "a refused login, a missing one, a dropped connection and a timeout" do
    assert {:error, %Failure{permanent?: true, needs_person?: true}} =
             Smtp.verdict({:error, {:no_more_hosts, {:permanent_failure, @host, :auth_failed}}})

    assert {:error, %Failure{permanent?: true, needs_person?: true, reason: "530 " <> _}} =
             Smtp.verdict(
               {:error, {:send, {:permanent_failure, @host, "530 5.7.0 Authentication required"}}}
             )

    assert {:error, %Failure{permanent?: false}} =
             Smtp.verdict(
               {:error, {:retries_exceeded, {:network_failure, @host, {:error, :econnrefused}}}}
             )

    assert {:error, %Failure{permanent?: false}} = Smtp.verdict({:error, :timeout})

    assert {:error, %Failure{permanent?: false}} =
             Smtp.verdict({:error, {:send, {:temporary_failure, @host, :tls_failed}}})
  end

  @tag subject: "platform/FR-308/login-forms-are-redacted"
  test "the AUTH PLAIN, LOGIN and basic forms of a login are redacted" do
    settings = [username: "mailer@org.test", password: "s3cret-pass"]

    forms =
      [
        Base.encode64(<<0, "mailer@org.test", 0, "s3cret-pass">>),
        Base.encode64("mailer@org.test:s3cret-pass"),
        Base.encode64("s3cret-pass"),
        "s3cret-pass"
      ]

    redacted = Smtp.redact({:error, Enum.join(forms, " ")}, settings)

    for form <- forms, do: refute(inspect(redacted) =~ form)
    assert inspect(redacted) =~ "[redacted]"
  end
end
