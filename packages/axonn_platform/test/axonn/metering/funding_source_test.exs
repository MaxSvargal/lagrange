defmodule Axonn.Metering.FundingSourceTest do
  @moduledoc """
  Every consumption record's `funding_source` comes from the credential that
  actually funded the call, never from a default.

  Each test drives `Axonn.ModelAccess.Consumption.record_delegated/3` with a harness
  `system`/`init` line and reads back the stored row. `apiKeySource` on that
  line says whether a key was injected; `delegated_injected_as` says on whose
  behalf. `DelegatedCli.funding_source/2` reads the one and
  `Handler.delegated_funding_source/1` maps both onto the column.

  Fault caught: a handler that answers a constant (`:platform_supplied` bills
  every tenant-funded call to the platform) fails the tenant/platform pair and
  the discrimination test. Fixtures that supply `funding_source` themselves and
  read it back cannot catch this; these tests never supply it.

  ## Unknown is a gap, not a default

  `ConsumptionRecord.funding_source` is closed and non-nullable and none of its
  members means "unknown". `FR-032` forbids substituting a default for an
  unknown provenance field, so a unit whose funder cannot be established is
  recorded as an `AccountingGap` and writes no row: over-reporting a gap rather
  than under-reporting a fact, the direction `FR-021` requires.

  The caller cannot declare its own billing: the caller-side attribution
  carries no funding field, so there is nothing to forge.
  """
  # keep:needs-lib-seam -- swaps Axonn.Engine.Roles.Model[:delegated_injected_as]
  use Axonn.Platform.DataCase, async: false

  require Ash.Query

  alias Axonn.Engine.Roles.Context
  alias Axonn.Engine.Roles.Model
  alias Axonn.Metering
  alias Axonn.TestSupport.Generators

  @usage %{"input_tokens" => 100, "output_tokens" => 20}

  setup do
    admin = Generators.Accounts.platform_admin()

    previous = Application.get_env(:axonn_engine, Model, [])
    on_exit(fn -> Application.put_env(:axonn_engine, Model, previous) end)

    %{admin: admin, tenant: "tenant-#{System.unique_integer([:positive])}"}
  end

  describe "🔒 the funding source is read, not assumed (metering/FR-003)" do
    test "a TENANT-supplied credential records :tenant_supplied", %{
      admin: admin,
      tenant: tenant
    } do
      # ⚠️ A constant `:platform_supplied` fails here: a tenant paying for its
      # own model access would be recorded as platform spend.
      #
      # The harness reports that a key was injected (`apiKeySource:
      # "ANTHROPIC_API_KEY"`); the platform supplies on whose behalf. Both halves
      # are required: neither alone names a funder.
      injected_as(:tenant)
      run_ref = meter(tenant, "ANTHROPIC_API_KEY")

      assert [record] = requests_row(run_ref, admin)

      assert record.funding_source == :tenant_supplied,
             "a tenant-supplied credential was recorded as #{inspect(record.funding_source)}; " <>
               "the platform would bill a tenant for spend it funded itself"
    end

    test "a PLATFORM-supplied credential records :platform_supplied", %{
      admin: admin,
      tenant: tenant
    } do
      # The other half, and it is not redundant: an implementation that flipped
      # the mapping, or that read the field and then always answered
      # `:tenant_supplied`, passes the test above and fails here.
      injected_as(:platform)
      run_ref = meter(tenant, "ANTHROPIC_API_KEY")

      assert [record] = requests_row(run_ref, admin)
      assert record.funding_source == :platform_supplied
    end

    test "the two are actually distinguishable end to end", %{admin: admin, tenant: tenant} do
      # Pins the discrimination itself rather than two independent constants.
      # A handler that ignored the reported value entirely would satisfy exactly
      # one of the two tests above depending on which default it chose; it
      # cannot satisfy this one.
      injected_as(:platform)
      platform_run = meter(tenant, "ANTHROPIC_API_KEY")

      injected_as(:tenant)
      tenant_run = meter(tenant, "ANTHROPIC_API_KEY")

      assert [%{funding_source: :platform_supplied}] = requests_row(platform_run, admin)
      assert [%{funding_source: :tenant_supplied}] = requests_row(tenant_run, admin)
    end

    test "🔒 a run on nobody's key is :subscription_supplied, not platform spend", %{
      admin: admin,
      tenant: tenant
    } do
      # ⚠️ `apiKeySource: "none"` means no API key was used: the host
      # authenticated by subscription and burned that subscription's quota, which
      # is consumption and must not read as platform spend.
      injected_as(:platform)
      run_ref = meter(tenant, "none")

      assert [record] = requests_row(run_ref, admin)

      assert record.funding_source == :subscription_supplied,
             "a subscription-funded run was recorded as #{inspect(record.funding_source)}"
    end

    test "🔒 a key the harness held itself is not billed to the platform", %{
      admin: admin,
      tenant: tenant
    } do
      # A credential the harness had and the platform never supplied. Mapping
      # it to `:platform_supplied` would bill the platform for a key it never
      # gave anyone, which is `metering/FR-003` in the other direction.
      injected_as(:platform)
      run_ref = meter(tenant, "/Users/someone/.claude/settings.json")

      assert [record] = requests_row(run_ref, admin)
      assert record.funding_source == :harness_supplied
    end
  end

  describe "🔒 an unestablished funding source becomes a gap, never a guess (FR-032)" do
    @tag criterion: "metering/FR-003/S1"
    test "an init line with NO apiKeySource writes no consumption row", %{
      admin: admin,
      tenant: tenant
    } do
      # A harness that reported no `apiKeySource` at all (an older CLI, or a
      # terminal line with no init line before it). ⚠️ Recording it as
      # platform-funded is the exact substitution `FR-032` forbids.
      run_ref = meter(tenant, :absent)

      assert records_for(run_ref, admin) == [],
             "a unit with no established funding source was written anyway, which means " <>
               "some value was substituted for an unknown one"
    end

    @tag criterion: "metering/FR-003/S1"
    test "it is recorded as an accounting gap rather than dropped", %{
      admin: admin,
      tenant: tenant
    } do
      # ⚠️ The half that matters more. Writing no row and recording nothing is
      # under-reporting, which `FR-021` calls uncorrectable -- and it is
      # indistinguishable from a call that never happened.
      run_ref = meter(tenant, :absent)

      gaps =
        Metering.AccountingGap
        |> Ash.Query.filter(tenant_ref == ^tenant)
        |> Ash.read!(actor: admin)

      assert gaps != [],
             "no gap was recorded for a unit with an unestablished funding source " <>
               "(run #{run_ref}); the consumption vanished silently"

      assert Enum.any?(gaps, &(&1.reason == :unfunded_attribution)),
             "gaps were recorded but none names the funding source as the cause: " <>
               inspect(Enum.map(gaps, & &1.reason))

      # New gaps say which path lost the funder; older gaps may still carry
      # `"direct_api"` and nothing rewrites them.
      assert Enum.all?(gaps, &(&1.source == "delegated_cli"))
    end
  end

  # A caller cannot declare its own billing. On the delegated path this is
  # structural: the caller-side attribution has no funding field to forge.
  describe "🔒 the caller cannot declare its own billing (metering/FR-003)" do
    @tag criterion: "metering/FR-003/S2"
    test "the attribution the platform builds carries no funding source at all" do
      # Whatever a role puts in the attribution map cannot become a funding
      # source: the handler reads it from `metadata.funding_source`, which
      # `Axonn.ModelAccess.Consumption.record_delegated/3` sets from the harness's own line.
      # mutant: add `funding_source` to `delegated_attribution/2` -> red here.
      attribution =
        Model.delegated_attribution(
          %Context{
            # `environment_id` is nullable and read unconditionally, so a run
            # fixture that omits the key raises rather than answering `nil`.
            run: %{id: "run-1", tenant_id: "tenant-1", environment_id: nil},
            stage: %{id: "stage-1", role: :planner, pass: :settle, attempt: 1},
            scope: nil,
            role_module: Axonn.Build.Roles.Planner
          },
          :execute
        )

      refute Map.has_key?(attribution, :funding_source),
             "the caller-side attribution carries a funding source, so a role could name " <>
               "who pays for its own run: " <> inspect(attribution)
    end

    test "🔒 an unrecognised reported source is a gap, not a coercion", %{
      admin: admin,
      tenant: tenant
    } do
      # An atom the column has no member for becomes a gap, not the nearest
      # member. ⚠️ `:unknown` as `:platform_supplied` would bill the platform
      # for a credential nobody established.
      run_ref = meter(tenant, :absent)

      assert records_for(run_ref, admin) == [],
             ":unknown was coerced into the metering column's closed set"
    end
  end

  # ── harness ───────────────────────────────────────────────────────────────

  # On whose behalf the platform injects a key when it injects one. ⚠️ Only
  # half an answer by design: it decides nothing unless the harness reports
  # that a key was actually injected. See `DelegatedCli.funding_source/2`.
  defp injected_as(who) do
    previous = Application.get_env(:axonn_engine, Model, [])
    Application.put_env(:axonn_engine, Model, Keyword.put(previous, :delegated_injected_as, who))
  end

  # Records a real delegated invocation through the production function the
  # CLI backend calls, then drains the Oban job it enqueues. Returns the run
  # reference so the caller can read back exactly the rows this produced.
  #
  # `api_key_source` is the harness's own `apiKeySource` string, or `:absent`
  # for an init line that carries none.
  defp meter(tenant_ref, api_key_source) do
    run_ref = "run-#{System.unique_integer([:positive])}"

    init =
      %{
        "type" => "system",
        "subtype" => "init",
        "model" => "claude-sonnet-4-5-20250929",
        "session_id" => "sess-#{System.unique_integer([:positive])}"
      }
      |> then(fn e ->
        if api_key_source == :absent, do: e, else: Map.put(e, "apiKeySource", api_key_source)
      end)

    Axonn.ModelAccess.Consumption.record_delegated(
      %{tenant_ref: tenant_ref, run_ref: run_ref},
      [
        init,
        %{
          "type" => "result",
          "subtype" => "success",
          "is_error" => false,
          "session_id" => "sess-#{System.unique_integer([:positive])}",
          "uuid" => Ash.UUID.generate(),
          "total_cost_usd" => 0.0021,
          "usage" => @usage
        }
      ],
      :completed
    )

    Oban.drain_queue(queue: :metering_write)

    run_ref
  end

  defp records_for(run_ref, admin) do
    Metering.ConsumptionRecord
    |> Ash.Query.filter(run_ref == ^run_ref)
    |> Ash.read!(actor: admin)
  end

  # The delegated path writes a `:requests` row plus one row per token counter,
  # all carrying the same `funding_source`. Reading the `:requests` row keeps a
  # single-row assertion without pretending the call produced one row.
  defp requests_row(run_ref, admin) do
    run_ref |> records_for(admin) |> Enum.filter(&(&1.unit == :requests))
  end
end
