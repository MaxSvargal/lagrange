defmodule Axonn.Accounts.IdentityMailTest do
  @moduledoc """
  The cancel/retry split, which is `accounts/FR-009`'s enforcement point.

  ## Why this module exists alongside the contract graders

  `contract/unisender_outcomes_test.exs` grades the same split and is the
  authority on it. It cannot currently run: all five of its `perform_job/2`
  call sites resolve the worker with `String.to_existing_atom(job.worker)`,
  which raises on the unprefixed name Oban stores — see **SCR-003**. This module
  asserts the same three outcomes through `Module.safe_concat/1`, so the
  behaviour is verified while that escalation is outstanding, and it stays
  afterwards as the unit-level counterpart the graders sit above.

  ⚠️ `async: false`: binding a `Swoosh.ApiClient` and moving the credential are
  both global.
  """
  # keep:needs-lib-seam -- swaps swoosh.:api_client
  use Axonn.Platform.DataCase, async: false
  use Oban.Testing, repo: Axonn.Platform.TestRepo

  alias Axonn.Accounts.IdentityMail
  alias Axonn.Mailer.UnisenderGo.Credential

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

  defp enqueued_job do
    {:ok, %Oban.Job{} = job} = IdentityMail.deliver_later(email())
    job
  end

  # The resolution SCR-003 proposes for the graders, and the reason it is worth
  # the round trip: it asserts the sender enqueued THIS worker rather than the
  # test naming one.
  defp perform(%Oban.Job{} = job), do: perform_job(Module.safe_concat([job.worker]), job.args)

  describe "enqueuing" do
    test "🔒 inserts into the identity_mail queue and carries the four fields that vary" do
      job = enqueued_job()

      assert job.queue == "identity_mail"
      assert job.worker == "Axonn.Accounts.IdentityMail"

      assert job.args == %{
               "to" => ["recipient@example.test"],
               "subject" => "subject",
               "html" => "<p>body</p>",
               "text" => "body"
             }

      assert_enqueued(queue: :identity_mail)
    end

    test "🔒 the sending identity is applied at delivery, not at enqueue" do
      # ⚠️ No address in the args at all: a job in the table cannot carry a
      # stale `from`, because it never carried one.
      refute Map.has_key?(enqueued_job().args, "from")

      respond({:ok, 200, [], ~s({"status":"success","job_id":"j"})})
      assert :ok = perform(enqueued_job())

      assert_received {:email, delivered}
      assert delivered.from == Axonn.Mailer.Identity.from()
    end
  end

  describe "a provider that cannot be reached" do
    test "🔒 is retried" do
      for response <- [
            {:ok, 429, [], ~s({"status":"error","message":"Too many requests"})},
            {:ok, 503, [], ~s({"status":"error","message":"Service unavailable"})},
            {:error, :timeout}
          ] do
        respond(response)

        assert {:error, {:unreachable, _reason}} = perform(enqueued_job()),
               "#{inspect(response)} must leave the message due"
      end
    end
  end

  describe "a refusal" do
    test "🔒 of the request itself is cancelled, not retried" do
      respond({:ok, 400, [], ~s({"status":"error","message":"Bad body","code":1})})

      assert {:cancel, {:refused, 400, _message}} = perform(enqueued_job())
    end

    test "🔒 of the credential is held for the operator, not cancelled" do
      respond({:ok, 401, [], ~s({"status":"error","message":"Unauthorized","code":401})})

      assert {:snooze, _seconds} = perform(enqueued_job())
    end

    test "🔒 an unconfigured node holds rather than retrying at once" do
      previous = Application.get_env(:axonn, Credential)
      Application.delete_env(:axonn, Credential)
      on_exit(fn -> Application.put_env(:axonn, Credential, previous) end)

      assert {:snooze, _seconds} = perform(enqueued_job())
    end
  end

  describe "a recipient the provider declines" do
    test "🔒 is cancelled, and is not a transport failure" do
      respond(
        {:ok, 200, [],
         ~s({"status":"success","job_id":"j","failed_emails":{"recipient@example.test":"invalid"}})}
      )

      assert {:cancel, {:rejected_recipient, "recipient@example.test", "invalid"}} =
               perform(enqueued_job())
    end
  end

  describe "a delivery" do
    test "🔒 is :ok" do
      respond(
        {:ok, 200, [], ~s({"status":"success","job_id":"j1","emails":["recipient@example.test"]})}
      )

      assert :ok = perform(enqueued_job())
    end
  end

  # `config/test.exs` sets `testing: :manual`, so `Oban.drain_queue/1` and
  # `perform_job/2` run a job whether or not its queue is configured. In a
  # deployment a missing queue leaves every identity email in `oban_jobs`,
  # silently, so the queue's existence is asserted directly.
  #
  # mutant: rename the queue entry to `identity_mail_typo` -> red only on this describe.
  describe "the queue the worker names" do
    test "🔒 :identity_mail is a configured Oban queue" do
      queues = :axonn |> Application.fetch_env!(Oban) |> Keyword.fetch!(:queues)

      assert Keyword.has_key?(queues, :identity_mail),
             """
             `Axonn.Accounts.IdentityMail` enqueues into `:identity_mail`, but
             `config :axonn, Oban`'s `queues` does not list it. Every identity
             email would be inserted and never run.

             Configured: #{inspect(Keyword.keys(queues))}
             """

      # A ceiling, not a throughput target -- the provider rate-limits, and
      # a wide queue turns a burst into 429s the worker then sits out.
      assert Keyword.fetch!(queues, :identity_mail) == 2
    end
  end

  # Task 5.1. The design's first risk: a job's `args` carry the rendered email,
  # and the rendered email carries the link. `Oban.Plugins.Pruner` decides how
  # long a *completed* job keeps carrying it, and that number was chosen for
  # job history rather than for secrets -- so it is asserted here against the
  # lifetimes it has to respect, not left as a constant two files apart that
  # nobody compares.
  #
  # ⚠️ The Pruner is a single `max_age` for the whole table (per-queue overrides
  # are Oban Pro's `DynamicPruner`), so this is the only lever there is.
  describe "how long a completed job keeps the link it carried" do
    test "🔒 pruner retention does not outlive the tokens identity mail carries" do
      max_age =
        :axonn
        |> Application.fetch_env!(Oban)
        |> Keyword.fetch!(:plugins)
        |> Enum.find_value(fn
          {Oban.Plugins.Pruner, opts} -> Keyword.fetch!(opts, :max_age)
          _other -> nil
        end)

      assert is_integer(max_age),
             "`Oban.Plugins.Pruner` must be configured with an explicit `max_age`"

      # Read off the strategies rather than restated: a `token_lifetime` added
      # to either one moves this assertion with it.
      {:ok, confirmation} =
        AshAuthentication.Info.strategy(Axonn.Accounts.User, :confirm_new_user)

      {:ok, password} = AshAuthentication.Info.strategy(Axonn.Accounts.User, :password)

      lifetimes = [confirmation.token_lifetime, password.resettable.token_lifetime]
      shortest_token = lifetimes |> Enum.map(&seconds/1) |> Enum.min()

      assert max_age <= shortest_token,
             """
             A completed `Axonn.Accounts.IdentityMail` job holds the rendered
             confirmation or reset link in its `args`, and `Oban.Plugins.Pruner`
             would keep it #{max_age - shortest_token}s after the token inside
             it stopped working -- in a table operators read and paste.

             Pruner max_age: #{max_age}s
             Token lifetimes: #{inspect(lifetimes)}
             """
    end
  end

  defp seconds({count, :days}), do: count * 24 * 60 * 60
  defp seconds({count, :hours}), do: count * 60 * 60
  defp seconds({count, :minutes}), do: count * 60
  defp seconds({count, :seconds}), do: count
end
