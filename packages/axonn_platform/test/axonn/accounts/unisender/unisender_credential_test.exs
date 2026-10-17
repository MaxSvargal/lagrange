defmodule Axonn.Accounts.Unisender.UnisenderCredentialTest do
  @moduledoc """
  `accounts/FR-008` — one reader for the mail provider's credential, a refusal
  that dials nothing when there is none, and no path from a failure to a record
  that still contains the key.

  ## The redaction case is not hypothetical

  A `Req` error struct carries the request that produced it, request headers
  included, and the credential travels in `X-API-KEY`. A worker that put such an
  error into a job's `errors` column verbatim would write the key into a table
  operators read and paste. `Axonn.Design.Refero.Credential.redact/1` exists for
  the same reason and is the shape copied here.
  """
  # keep:needs-lib-seam -- swaps Axonn.Mailer.UnisenderGo.Credential
  use ExUnit.Case, async: false

  alias Axonn.Mailer.UnisenderGo
  alias Axonn.Mailer.UnisenderGo.Credential

  @variable "UNISENDER_GO_API_KEY"

  defp repo_root, do: Path.expand("../../../../../..", __DIR__)

  # ⚠️ A wrong root makes a scan of zero files, which reads as "no literals
  # found" and as "no reader found" -- one vacuous pass and one unsatisfiable
  # failure. Assert the root before scanning through it.
  defp apps_root do
    root = repo_root()
    assert File.dir?(Path.join(root, "apps")),
           "repo_root/0 does not resolve to the repository: #{repo_root()}"

    root
  end

  setup do
    Axonn.Accounts.Unisender.Support.Stub.bind()
    previous = Application.get_env(:axonn, Credential)

    on_exit(fn ->
      if previous,
        do: Application.put_env(:axonn, Credential, previous),
        else: Application.delete_env(:axonn, Credential)
    end)

    :ok
  end

  describe "an unconfigured node" do
    @tag scenario: "accounts/FR-008/S1"
    test "refuses without opening a connection" do
      Application.delete_env(:axonn, Credential)
      refute Credential.configured?()

      Axonn.Accounts.Unisender.Support.Stub.record_calls(self())

      email =
        Swoosh.Email.new()
        |> Swoosh.Email.from({"Axonn", "noreply@axonn.io"})
        |> Swoosh.Email.to("someone@example.test")
        |> Swoosh.Email.subject("subject")
        |> Swoosh.Email.html_body("<p>body</p>")

      assert {:error, {:refused, :not_configured, _message}} = UnisenderGo.deliver(email, [])

      refute_receive {:unisender_request, _url, _body}, 200
    end
  end

  describe "the credential's name" do
    @tag scenario: "accounts/FR-008/S2"
    test "occurs in exactly one module under apps/" do
      readers =
        [Path.join(apps_root(), "apps/**/*.ex"), Path.join(apps_root(), "packages/axonn_platform/lib/**/*.ex")]
        |> Enum.flat_map(&Path.wildcard/1)
        |> Enum.filter(&String.contains?(File.read!(&1), @variable))
        |> Enum.map(&Path.relative_to(&1, repo_root()))

      assert length(readers) == 1,
             """
             `#{@variable}` must be named by exactly one module (`accounts/FR-008`).
             Found in:
             #{Enum.map_join(readers, "\n", &("  " <> &1))}
             """
    end
  end

  describe "a provider failure" do
    @tag scenario: "accounts/FR-008/S3"
    test "carries no credential once it is recorded" do
      key = "test-key-#{System.unique_integer([:positive])}"
      Application.put_env(:axonn, Credential, key: key)

      # The shape a transport failure actually has: the request that produced
      # it, headers and all.
      failure = %{
        reason: :timeout,
        request: %{
          url: "https://go2.unisender.ru/ru/transactional/api/v1/email/send.json",
          headers: [{"x-api-key", key}, {"content-type", "application/json"}]
        }
      }

      redacted = Credential.redact(failure)

      refute inspect(redacted, limit: :infinity) =~ key
      assert inspect(redacted, limit: :infinity) =~ "REDACTED"
    end
  end
end
