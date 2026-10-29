defmodule Lagrange.Promoted.HoldMailWhileItsCredentialIsRefused.CredentialHeldTest do
  @moduledoc """
  `accounts/FR-009/S4` -- a refused credential is held, not ended.
  `accounts/FR-036/S4` -- a refusal of the request itself still ends it.

  The provider is a `Swoosh.ApiClient` answering what the test put in
  `:persistent_term`, which is global, hence `async: false`.
  """
  # Sync: app_env -- swaps swoosh.:api_client
  use Lagrange.Platform.DataCase, async: false
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  import ExUnit.CaptureLog

  alias Lagrange.Accounts.IdentityMail
  alias Lagrange.Mailer.UnisenderGo.Credential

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
    LagrangeTestKit.State.global_config(:swoosh, api_client: Client)

    on_exit(fn -> :persistent_term.erase({Client, :response}) end)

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

  defp unconfigured do
    LagrangeTestKit.Config.without_config(:lagrange_platform, [Credential])
  end

  describe "accounts/FR-009/S4" do
    @describetag scenario: "accounts/FR-009/S4"

    test "a refused key is held for later and logged, not cancelled" do
      for status <- [401, 403] do
        respond({:ok, status, [], ~s({"status":"error","message":"bad key","code":#{status}})})

        log =
          capture_log(fn ->
            assert {:snooze, seconds} = perform()
            assert seconds >= @hour
          end)

        assert log =~ "recipient@example.test"
      end
    end

    @tag subject: "Lagrange.Accounts.IdentityMail/no-key-configured-is-held"
    test "no key configured is held the same way" do
      unconfigured()

      assert {:snooze, seconds} = perform()
      assert seconds >= @hour
    end

    @tag subject: "Lagrange.Accounts.IdentityMail/message-still-refused-after-two"
    test "a message still refused after two days ends, and the end is logged" do
      respond({:ok, 401, [], ~s({"status":"error","message":"bad key","code":401})})

      assert {:snooze, _seconds} = perform(inserted_at: hours_ago(47))

      log =
        capture_log(fn ->
          assert {:cancel, {:refused, 401, _message}} = perform(inserted_at: hours_ago(49))
        end)

      assert log =~ "will not be retried"
    end

    @tag subject: "Lagrange.Accounts.IdentityMail/person-waiting-on-mail-is"
    test "a person waiting on the mail is told it is queued" do
      respond({:ok, 401, [], ~s({"status":"error","message":"bad key","code":401})})

      assert :deferred = IdentityMail.deliver_now(email())

      assert [job] = all_enqueued(worker: IdentityMail)
      assert DateTime.diff(job.scheduled_at, DateTime.utc_now()) >= @hour - 60
    end
  end

  describe "accounts/FR-036/S4" do
    @describetag scenario: "accounts/FR-036/S4"

    test "a refused request is cancelled, answered as refused, and nothing is queued" do
      respond({:ok, 400, [], ~s({"status":"error","message":"Bad body","code":1})})

      assert {:cancel, {:refused, 400, _message}} = perform()
      assert {:error, {:refused, 400, _message}} = IdentityMail.deliver_now(email())
      assert [] = all_enqueued(worker: IdentityMail)
    end
  end
end
