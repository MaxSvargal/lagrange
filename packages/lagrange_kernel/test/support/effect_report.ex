defmodule Lagrange.Platform.TestSupport.EffectReport do
  @moduledoc """
  A tenant note that notifies `:report_failed` through the `Notify` effect
  when it fails (`accounts/FR-091`). Here, not in the test, so it compiles
  before protocols are consolidated.
  """
  use Ash.Resource,
    domain: Lagrange.Platform.TestSupport.EffectReports,
    fragments: [Lagrange.Resource.PlatformRepo],
    data_layer: AshPostgres.DataLayer,
    extensions: [Lagrange.Resource, Lagrange.Resource.Effects]

  postgres do
    table("tenant_notes")
  end

  tenant_isolation do
    isolated?(:by_check)
    reason("attribute multitenancy filters every read to the scope's tenant")
  end

  tenant_content do
    key(:tenant_id)
    kept("a test view of `tenant_notes`; `TenantNote` declares the table's removal")
  end

  effects do
    effect(:notify_report_failed,
      on: [:fail],
      run: Lagrange.Accounts.Notification.Notify,
      payload: &%{subject: :report_failed, subject_ref: &1.id, name: &1.body}
    )
  end

  attributes do
    uuid_v7_primary_key(:id)
    attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
    attribute(:body, :string, allow_nil?: false, public?: true)
  end

  actions do
    defaults([:read, create: [:body]])

    update :fail do
      accept([:body])
    end
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
  end
end

defmodule Lagrange.Platform.TestSupport.EffectReports do
  @moduledoc "The test-only domain of `Lagrange.Platform.TestSupport.EffectReport`."
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Lagrange.Platform.TestSupport.EffectReport)
  end
end
