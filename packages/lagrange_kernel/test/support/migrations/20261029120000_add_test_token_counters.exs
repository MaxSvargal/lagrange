defmodule Lagrange.Platform.TestSupport.Migrations.AddTestTokenCounters do
  @moduledoc "The table of `Lagrange.Platform.TestSupport.TokenCounter`, keyed by its token, with its policy (`platform/FR-078`)."
  use Ecto.Migration

  def up do
    create table(:test_token_counters, primary_key: false) do
      add(:api_token_id, references(:api_tokens, type: :uuid, on_delete: :delete_all),
        primary_key: true
      )

      add(:tenant_id, :uuid, null: false)
      add(:uses, :bigint, null: false, default: 0)
    end

    create(index(:test_token_counters, [:tenant_id]))

    execute(
      ~s{CREATE POLICY lagrange_tenant ON "test_token_counters" USING ("tenant_id" = NULLIF(current_setting('lagrange.tenant', true), '')::uuid) WITH CHECK ("tenant_id" = NULLIF(current_setting('lagrange.tenant', true), '')::uuid)}
    )
  end

  def down do
    drop(table(:test_token_counters))
  end
end
