defmodule Lagrange.Accounts.IdentityMailTest do
  @moduledoc """
  `Lagrange.Accounts.IdentityMail` enqueues the fields that vary and applies the
  sending identity at delivery (`accounts/FR-009`).
  """
  # Sync: app_env -- the stub binds the node-wide Swoosh :api_client.
  use Lagrange.Platform.DataCase, async: false
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  alias Lagrange.Accounts.IdentityMail
  alias Lagrange.Accounts.Unisender.Support.Stub
  alias Lagrange.Mailer.UnisenderGo.Credential

  setup do
    Stub.bind()
    LagrangeTestKit.Config.with_config(:lagrange_platform, %{Credential => [key: "stub-key"]})
    :ok
  end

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

  defp perform(%Oban.Job{} = job), do: perform_job(Module.safe_concat([job.worker]), job.args)

  @tag subject: "accounts/FR-009/inserts-into-identity-mail-queue"
  test "🔒 inserts into the identity_mail queue and carries the four fields that vary" do
    job = enqueued_job()

    assert job.queue == "identity_mail"
    assert job.worker == "Lagrange.Accounts.IdentityMail"

    assert job.args == %{
             "to" => ["recipient@example.test"],
             "subject" => "subject",
             "html" => "<p>body</p>",
             "text" => "body"
           }
  end

  @tag subject: "accounts/FR-009/sending-identity-applied-delivery-not"
  test "🔒 the sending identity is applied at delivery, not at enqueue" do
    refute Map.has_key?(enqueued_job().args, "from")

    Stub.record_calls(self())
    assert :ok = perform(enqueued_job())

    assert_received {:unisender_request, _url, body}

    assert body
           |> IO.iodata_to_binary()
           |> String.contains?(Lagrange.Mailer.Identity.from() |> elem(1))
  end

  @tag subject: "accounts/FR-009/is-ok"
  test "🔒 a delivery is :ok" do
    Stub.respond(
      {:ok, 200, [], ~s({"status":"success","job_id":"j1","emails":["recipient@example.test"]})}
    )

    assert :ok = perform(enqueued_job())
  end
end
