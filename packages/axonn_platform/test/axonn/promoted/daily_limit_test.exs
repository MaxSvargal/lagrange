defmodule Axonn.Promoted.DeferIdentityMailOnProviderDailyLimit.DailyLimitTest do
  @moduledoc """
  Promoted out of the archived change defer-identity-mail-on-provider-daily-limit.

  `accounts/FR-036/S1` -- the daily limit holds the message for later.
  `accounts/FR-036/S2` -- a limit older than two days ends it, logged.
  `accounts/FR-036/S3` -- a person waiting on the mail is told it is queued.
  `accounts/FR-036/S4` -- any other refusal is still a refusal.

  The provider is a `Swoosh.ApiClient` answering what the test put in
  `:persistent_term`, which is global, hence `async: false`.
  """
  # Sync: swaps swoosh.:api_client
  use Axonn.Platform.DataCase, async: false
  use Oban.Testing, repo: Axonn.Platform.TestRepo

  import ExUnit.CaptureLog

  alias Axonn.Accounts.IdentityMail
  alias Axonn.Accounts.PasswordReset
  alias Axonn.Mailer.UnisenderGo
  alias Axonn.Platform.TestSupport.Generators

  @limited ~s({"status":"error","message":"Daily limit exceeded","code":1599})
  @hour 60 * 60

  defmodule Client do
    @moduledoc "A `Swoosh.ApiClient` answering whatever the test put in `:persistent_term`."
    @behaviour Swoosh.ApiClient

    @impl true
    def init, do: :ok

    @impl true
    def post(_url, _headers, _body, _email), do: :persistent_term.get({__MODULE__, :response})
  end

  setup do
    previous = Application.get_env(:swoosh, :api_client)
    Application.put_env(:swoosh, :api_client, Client)

    on_exit(fn ->
      Application.put_env(:swoosh, :api_client, previous)
      :persistent_term.erase({Client, :response})
    end)

    :ok
  end

  defp respond(response), do: :persistent_term.put({Client, :response}, response)

  defp email do
    Swoosh.Email.new()
    |> Swoosh.Email.from({"Axonn", "noreply@axonn.test"})
    |> Swoosh.Email.to("recipient@example.test")
    |> Swoosh.Email.subject("subject")
    |> Swoosh.Email.html_body("<p>body</p>")
    |> Swoosh.Email.text_body("body")
  end

  defp perform(opts \\ []), do: perform_job(IdentityMail, IdentityMail.args(email()), opts)

  defp hours_ago(hours), do: DateTime.add(DateTime.utc_now(), -hours * @hour, :second)

  describe "accounts/FR-036/S1" do
    @tag subject: "Axonn.Mailer.UnisenderGo/daily-limit-is-held-for"
    test "the daily limit is held for later, not refused and not retried at once" do
      respond({:ok, 403, [], @limited})

      assert {:error, {:unreachable, {:limited, 403, message}}} =
               UnisenderGo.deliver(email(), [])

      assert message =~ "Daily limit"
      assert {:snooze, seconds} = perform()
      assert seconds >= @hour
    end

    @tag subject: "Axonn.Accounts.IdentityMail/code-provider-sends-as-text"
    test "a code the provider sends as text, or on a 200, is the same answer" do
      for response <- [
            {:ok, 403, [], ~s({"status":"error","message":"limit","code":"1599"})},
            {:ok, 200, [], ~s({"status":"error","message":"limit","code":1599})}
          ] do
        respond(response)
        assert {:snooze, _seconds} = perform(), "#{inspect(response)} must be held"
      end
    end
  end

  describe "accounts/FR-036/S2" do
    @tag subject: "Axonn.Accounts.IdentityMail/message-still-limited-after-two"
    test "a message still limited after two days ends, and the end is logged" do
      respond({:ok, 403, [], @limited})

      assert {:snooze, _seconds} = perform(inserted_at: hours_ago(47))

      log =
        capture_log(fn ->
          assert {:cancel, {:unreachable, {:limited, 403, _message}}} =
                   perform(inserted_at: hours_ago(49))
        end)

      assert log =~ "recipient@example.test"
      assert log =~ "will not be retried"
    end
  end

  describe "accounts/FR-036/S3" do
    @tag subject: "Axonn.Accounts.IdentityMail/send-person-waits-on-is"
    test "a send the person waits on is queued for later and answered as deferred" do
      respond({:ok, 403, [], @limited})

      assert :deferred = IdentityMail.deliver_now(email())

      assert [job] = all_enqueued(worker: IdentityMail)
      assert job.args["to"] == ["recipient@example.test"]
      assert DateTime.diff(job.scheduled_at, DateTime.utc_now()) >= @hour - 60
    end

    @tag subject: "Axonn.Accounts.PasswordReset/password-reset-request-in-that"
    test "a password-reset request in that state is deferred, not failed" do
      {user, _password} = Generators.Accounts.user()
      respond({:ok, 403, [], @limited})

      assert :deferred = PasswordReset.request(to_string(user.email))

      assert [job] =
               [worker: IdentityMail]
               |> all_enqueued()
               |> Enum.filter(&(&1.args["subject"] == "Reset your password"))

      assert job.args["to"] == [to_string(user.email)]
      assert job.args["html"] =~ "/password-reset/"
      assert DateTime.diff(job.scheduled_at, DateTime.utc_now()) >= @hour - 60
    end
  end

  describe "accounts/FR-036/S4" do
    @tag subject: "Axonn.Accounts.IdentityMail/refusal-that-is-not-daily"
    test "a refusal that is not the daily limit is cancelled, and says so to the person" do
      for body <- [
            ~s({"status":"error","message":"Bad body","code":1}),
            ~s({"status":"error","message":"Bad body"})
          ] do
        respond({:ok, 400, [], body})

        assert {:cancel, {:refused, 400, _message}} = perform()
      end

      respond({:ok, 400, [], ~s({"status":"error","message":"Bad body","code":1})})
      assert {:error, {:refused, 400, _message}} = IdentityMail.deliver_now(email())
      assert [] = all_enqueued(worker: IdentityMail)
    end
  end
end
