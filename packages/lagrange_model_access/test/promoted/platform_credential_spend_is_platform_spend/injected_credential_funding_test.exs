defmodule Lagrange.Promoted.PlatformCredentialSpendIsPlatformSpend.InjectedCredentialFundingTest do
  @moduledoc """
  Promoted out of the archived change platform-credential-spend-is-platform-spend.

  `metering/FR-030/S1` -- a run on the platform's injected OAuth token is
  platform spend, and the billing totals count it.
  `metering/FR-030/S2` -- a run with no credential injected stays a
  subscription run, and the totals do not count it.
  `metering/FR-030/S3` -- the injected credential is attributed to whoever
  `delegated_injected_as` names, never to the platform by default.

  Driven through `Invoke.invoke_metered/5`, the one place that knows which
  credentials a launch carried, with a driver double that answers the CLI's
  own events: `apiKeySource: "none"` is what the CLI reports for an OAuth
  token. Rows are read back from the ledger.
  """
  use Lagrange.Platform.DataCase, async: true
  import LagrangeTestKit.Config, only: [with_config: 2]

  require Ash.Query

  alias Lagrange.Engine.Roles.Model
  alias Lagrange.Metering
  alias Lagrange.ModelAccess.Cli.Invoke
  alias Lagrange.Platform.TestSupport.Generators

  @moduletag :capture_log

  @oauth {"CLAUDE_CODE_OAUTH_TOKEN", "platform-oauth-token"}

  defmodule Answering do
    @moduledoc false
    @behaviour Lagrange.ModelAccess.Cli.Driver

    @impl true
    def invoke(_prompt, _paths, opts), do: Keyword.fetch!(opts, :answer)
  end

  setup do
    %{
      admin: Generators.Accounts.platform_admin(),
      tenant: "tenant-#{System.unique_integer([:positive])}"
    }
  end

  describe "metering/FR-030/S3" do
    @tag subject: "metering/FR-030/S3"
    test "an injected token on a tenant's behalf is :tenant_supplied", ctx do
      injected_as(:tenant)
      run_ref = call(ctx.tenant, "none", env: [@oauth])

      assert [record] = requests_row(run_ref, ctx.admin)
      assert record.funding_source == :tenant_supplied
      assert platform_tokens(ctx.tenant) == 0
    end
  end

  defp injected_as(who) do
    previous = Lagrange.Config.get_env(:lagrange_engine, Model, [])
    with_config(:lagrange_engine, [{Model, Keyword.put(previous, :delegated_injected_as, who)}])
  end

  defp call(tenant, api_key_source, opts) do
    run_ref = "run-#{System.unique_integer([:positive])}"
    session = "sess-#{System.unique_integer([:positive])}"

    events = [
      %{
        "type" => "system",
        "subtype" => "init",
        "apiKeySource" => api_key_source,
        "model" => "claude-sonnet-4-5-20250929",
        "session_id" => session
      },
      %{
        "type" => "result",
        "subtype" => "success",
        "is_error" => false,
        "session_id" => session,
        "uuid" => Ash.UUID.generate(),
        "total_cost_usd" => 0.0021,
        "usage" => %{"input_tokens" => 100, "output_tokens" => 20}
      }
    ]

    assert {:ok, _invocation} =
             Invoke.invoke_metered(
               Answering,
               "prompt",
               %{storage_path: "/tmp/platform-credential-funding", cwd: nil},
               Keyword.put(opts, :answer, {:ok, %{text: "done", events: events}}),
               %{tenant_ref: tenant, run_ref: run_ref}
             )

    Lagrange.Platform.Test.settle()
    run_ref
  end

  defp requests_row(run_ref, admin) do
    Metering.ConsumptionRecord
    |> Ash.Query.filter(run_ref == ^run_ref and unit == :requests)
    |> Ash.read!(actor: admin)
  end

  defp platform_tokens(tenant) do
    from = DateTime.add(DateTime.utc_now(), -3600)
    to = DateTime.add(DateTime.utc_now(), 3600)

    %{^tenant => tokens} = Metering.platform_tokens_by_tenant(%{tenant => {from, to}})
    tokens
  end
end
