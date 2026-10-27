defmodule Lagrange.Accounts.Unisender.UnisenderOutcomesTest do
  @moduledoc """
  `accounts/FR-009` — a rejected recipient, a refused request and an unreachable
  provider are three answers, and two of them must not be retried.

  ## The case that makes this requirement exist

  Unisender Go answers HTTP 200 with a `failed_emails` map. A request that
  carried one address, succeeded at the transport level, and delivered to nobody
  is therefore indistinguishable from a delivery to any adapter that reads the
  status line. The first test below is that case; an implementation that treats
  200 as success fails it and nothing else.

  The retry half is graded through the worker rather than the adapter, because
  the retry decision is Oban's and `{:cancel, _}` versus `{:error, _}` is where
  it is taken.
  """
  # Sync: app_env -- the stub binds the node-wide Swoosh :api_client.
  use Lagrange.Platform.DataCase, async: false
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  alias Lagrange.Accounts.IdentityMail
  alias Lagrange.Mailer.UnisenderGo
  alias Lagrange.Mailer.UnisenderGo.Credential

  setup do
    Lagrange.Accounts.Unisender.Support.Stub.bind()
    LagrangeTestKit.Config.with_config(:lagrange_platform, %{Credential => [key: "stub-key"]})
    :ok
  end

  defp email do
    Swoosh.Email.new()
    |> Swoosh.Email.from({"Axonn", "noreply@example.com"})
    |> Swoosh.Email.to("recipient@example.test")
    |> Swoosh.Email.subject("subject")
    |> Swoosh.Email.html_body("<p>body</p>")
    |> Swoosh.Email.text_body("body")
  end

  defp job_for(email) do
    {:ok, %Oban.Job{} = job} = IdentityMail.deliver_later(email)
    job
  end

  describe "a recipient the provider declines" do
    @tag scenario: "accounts/FR-009/S1"
    test "is a rejected recipient, not a delivery and not a transport failure" do
      Lagrange.Accounts.Unisender.Support.Stub.respond(
        {:ok, 200, [],
         ~s({"status":"success","job_id":"j1","emails":[],"failed_emails":{"recipient@example.test":"invalid"}})}
      )

      assert {:error, {:rejected_recipient, "recipient@example.test", "invalid"}} =
               UnisenderGo.deliver(email(), [])

      # And it is not tried again: `{:cancel, _}` is Oban's "stop", `{:error, _}`
      # its "retry". The distinction is the requirement.
      job = job_for(email())

      assert {:cancel, {:rejected_recipient, _address, _verdict}} =
               perform_job(Module.safe_concat([job.worker]), job.args)
    end
  end

  describe "a request the provider rejects" do
    @tag scenario: "accounts/FR-009/S2"
    test "is a refusal, distinct from a rejected recipient, and is not retried" do
      Lagrange.Accounts.Unisender.Support.Stub.respond(
        {:ok, 400, [], ~s({"status":"error","message":"Bad body","code":1})}
      )

      assert {:error, {:refused, 400, _message}} = UnisenderGo.deliver(email(), [])

      job = job_for(email())

      assert {:cancel, {:refused, 400, _message}} =
               perform_job(Module.safe_concat([job.worker]), job.args)
    end
  end

  describe "a provider that cannot be reached" do
    @tag scenario: "accounts/FR-009/S3"
    test "is retried, and is distinct from both refusals" do
      for response <- [
            {:ok, 429, [], ~s({"status":"error","message":"Too many requests","code":429})},
            {:ok, 503, [], ~s({"status":"error","message":"Service unavailable","code":503})},
            {:error, :timeout}
          ] do
        Lagrange.Accounts.Unisender.Support.Stub.respond(response)

        assert {:error, {:unreachable, _reason}} = UnisenderGo.deliver(email(), [])

        job = job_for(email())

        assert {:error, {:unreachable, _reason}} =
                 perform_job(Module.safe_concat([job.worker]), job.args)
      end
    end
  end
end
