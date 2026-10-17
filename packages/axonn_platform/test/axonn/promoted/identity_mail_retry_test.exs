# Promoted from openspec/changes/identity-mail-keeps-trying-while-its-link-lives/contract/identity_mail_retry_test.exs.
# A scenario test stops running the day its change is archived.

defmodule Axonn.Promoted.IdentityMailKeepsTryingWhileItsLinkLives.IdentityMailRetryTest do
  @moduledoc """
  `accounts/FR-032` -- an identity mail the provider could not be reached for
  stays due for as long as the link it carries works, at a bounded interval,
  and is not sent once that link is dead.

  The jobs are built with `Oban.Testing.build_job/3`, so the schedule is read
  off the worker the way Oban reads it: `max_attempts` from the changeset the
  worker builds, the wait from `backoff/1`.
  """
  # Sync: swaps swoosh.:api_client
  use Axonn.Platform.DataCase, async: false
  use Oban.Testing, repo: Axonn.Platform.TestRepo

  import ExUnit.CaptureLog

  alias Axonn.Accounts.IdentityMail
  alias Axonn.Accounts.User

  @moduletag app: :axonn

  @half_hour 30 * 60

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
  defp unreachable, do: respond({:ok, 503, [], ~s({"status":"error","message":"down"})})

  defp delivered,
    do: respond({:ok, 200, [], ~s({"status":"success","job_id":"j","emails":["r@example.test"]})})

  defp args do
    %{
      "to" => ["r@example.test"],
      "subject" => "Confirm your email address",
      "html" => "<p>link</p>",
      "text" => "link"
    }
  end

  defp max_attempts do
    args() |> IdentityMail.new() |> Ecto.Changeset.get_field(:max_attempts)
  end

  defp wait_after(attempt) do
    IdentityMail |> Oban.Testing.build_job(args(), attempt: attempt) |> IdentityMail.backoff()
  end

  defp seconds({count, :days}), do: count * 24 * 60 * 60
  defp seconds({count, :hours}), do: count * 60 * 60
  defp seconds({count, :minutes}), do: count * 60
  defp seconds({count, :seconds}), do: count
  defp seconds(hours) when is_integer(hours), do: hours * 60 * 60

  # The shortest time any link an identity mail carries keeps working.
  defp link_life do
    {:ok, confirmation} = AshAuthentication.Info.strategy(User, :confirm_new_user)
    {:ok, password} = AshAuthentication.Info.strategy(User, :password)

    [confirmation.token_lifetime, password.resettable.token_lifetime]
    |> Enum.map(&seconds/1)
    |> Enum.min()
  end

  defp ago(seconds), do: DateTime.add(DateTime.utc_now(), -seconds, :second)

  describe "accounts/FR-032/S1" do
    @describetag scenario: "accounts/FR-032/S1"

    test "the retry schedule outlasts the life of the link" do
      waits = for attempt <- 1..(max_attempts() - 1), do: wait_after(attempt)

      assert Enum.sum(waits) >= link_life(),
             "the schedule of #{max_attempts()} attempts spans #{Enum.sum(waits)}s; " <>
               "the link works for #{link_life()}s"
    end

    @tag subject: "Axonn.Accounts.IdentityMail/message-that-failed-its-fifth"
    test "a message that failed its fifth attempt is still due" do
      unreachable()

      assert max_attempts() > 5

      assert {:error, {:unreachable, _reason}} =
               perform_job(IdentityMail, args(), attempt: 5, inserted_at: ago(2 * 3600))
    end
  end

  describe "accounts/FR-032/S2" do
    @describetag scenario: "accounts/FR-032/S2"

    test "no wait between attempts passes half an hour" do
      for attempt <- 1..max_attempts() do
        assert wait_after(attempt) <= @half_hour,
               "attempt #{attempt} waits #{wait_after(attempt)}s"
      end
    end

    @tag subject: "Axonn.Accounts.IdentityMail/first-retry-comes-within-minute"
    test "the first retry comes within a minute" do
      assert wait_after(1) <= 60
    end
  end

  describe "accounts/FR-032/S3" do
    @describetag scenario: "accounts/FR-032/S3"

    test "a message whose link has died is not sent" do
      delivered()

      log =
        capture_log([level: :warning], fn ->
          assert {:cancel, _reason} =
                   perform_job(IdentityMail, args(), inserted_at: ago(link_life() + 60))
        end)

      refute_received {:email, _delivered}
      assert log =~ "r@example.test"
    end

    @tag subject: "Axonn.Accounts.IdentityMail/message-whose-link-still-works"
    test "a message whose link still works is sent" do
      delivered()

      assert :ok = perform_job(IdentityMail, args(), inserted_at: ago(link_life() - 60))
      assert_received {:email, _delivered}
    end
  end

  describe "accounts/FR-032/S4" do
    @describetag scenario: "accounts/FR-032/S4"

    test "the last failed attempt says the message will not be sent" do
      unreachable()

      log =
        capture_log([level: :warning], fn ->
          assert {:error, {:unreachable, _reason}} =
                   perform_job(IdentityMail, args(), attempt: max_attempts())
        end)

      assert log =~ "r@example.test"
      assert log =~ "will not be retried"
    end

    @tag subject: "Axonn.Accounts.IdentityMail/earlier-failed-attempt-logs-nothing"
    test "an earlier failed attempt logs nothing" do
      unreachable()

      log =
        capture_log([level: :warning], fn ->
          assert {:error, {:unreachable, _reason}} =
                   perform_job(IdentityMail, args(), attempt: 1)
        end)

      refute log =~ "will not be retried"
    end
  end
end
