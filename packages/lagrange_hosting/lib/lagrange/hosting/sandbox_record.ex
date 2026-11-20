defmodule Lagrange.Hosting.SandboxRecord do
  @moduledoc """
  the product's binding of `AshSandbox.RegistryTemplate`.

  The registry row — **not** the running thing itself, which is exactly why
  reconciliation exists. The mechanism reports actual state through
  `status/1`; this records what the platform believes. When the two disagree,
  reconciliation is what notices.
  """
  @moduledoc tier: :public
  use AshSandbox.RegistryTemplate,
    data_layer: AshPostgres.DataLayer,
    domain: Lagrange.Hosting,
    repo: Application.compile_env!(:lagrange_kernel, :repo),
    table: "hosting_records",
    extensions: [Lagrange.Resource]

  tenant_isolation do
    isolated?(:by_check)
    reason("the template's owner check compares owner_ref with the actor's")
  end

  tenant_content do
    key(:owner_ref)
  end

  actions do
    update :retry_start do
      description """
      Records that a start is under way again after a failure the host caused,
      and clears that failure, so the starting sandbox shows no stale cause
      (`sandbox/FR-313`).
      """

      accept []
      change set_attribute(:state, :starting)
      change set_attribute(:failure_reason, nil)
      change set_attribute(:failure_detail, nil)
      change atomic_update(:state_changed_at, expr(now()))
    end

    update :withdraw_start do
      description """
      Withdraws a start that waited for room past its bound with nobody asking
      for it: the record reads `stopped`, with the detail `start_withdrawn` and
      no failure reason, so a visitor's next request starts it again
      (`sandbox/FR-323`).
      """

      accept []
      change set_attribute(:state, :stopped)
      change set_attribute(:address, nil)
      change set_attribute(:failure_reason, nil)
      change set_attribute(:failure_detail, "start_withdrawn")
      change atomic_update(:state_changed_at, expr(now()))
    end
  end

  postgres do
    custom_indexes do
      index([:owner_ref, :id], name: "hosting_records_owner_ref_id_index", concurrently: true)
    end
  end
end
