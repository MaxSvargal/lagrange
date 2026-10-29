defmodule Lagrange.Hosting.OperationRecord do
  @moduledoc """
  the product's binding of `AshSandbox.OperationRecordTemplate`.

  Attribution is stored rather than traversed, so a failed provision stays
  attributable after its saga rolls the environment row back — see the
  template's moduledoc.
  """
  use AshSandbox.OperationRecordTemplate,
    extensions: [Lagrange.Resource],
    data_layer: AshPostgres.DataLayer,
    domain: Lagrange.Hosting,
    repo: Application.compile_env!(:lagrange_resource, :repo),
    table: "hosting_operation_records"

  tenant_isolation do
    isolated?(:by_check)
    reason("the template's owner check compares owner_ref with the actor's")
  end

  tenant_content do
    key(:owner_ref)
  end

  actions do
    read :recent_for_sandbox do
      description("One sandbox's records at or after `since`, newest first (`studio/FR-426`).")

      argument(:sandbox_ref, :string, allow_nil?: false)
      argument(:since, :utc_datetime_usec, allow_nil?: false)

      filter(expr(sandbox_ref == ^arg(:sandbox_ref) and occurred_at >= ^arg(:since)))
      prepare(build(sort: [occurred_at: :desc]))
    end
  end

  postgres do
    custom_indexes do
      index([:owner_ref, :id],
        name: "hosting_operation_records_owner_ref_id_index",
        concurrently: true
      )

      index([:sandbox_ref, :occurred_at],
        name: "hosting_operation_records_sandbox_ref_occurred_at_index",
        concurrently: true
      )
    end
  end
end
