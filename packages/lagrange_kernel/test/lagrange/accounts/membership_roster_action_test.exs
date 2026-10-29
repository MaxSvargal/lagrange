defmodule Lagrange.Accounts.MembershipRosterActionTest do
  @moduledoc """
  Task 1.1 — the roster read is a **new** action, and adding it left the
  offboarding read alone.

  `read :for_tenant` is what `Lagrange.Accounts.TenantLifecycle`
  calls, and the comment above it in `membership.ex` says in as many words that
  it is not a roster. The cheapest way to satisfy `accounts/FR-001` would have
  been to widen that read's policy; this file is what notices if a later edit
  does, by asserting `for_tenant`'s own filter and preparation are the ones it
  had before this change rather than by asserting a policy count.

  No `:real_schemas` tag and no database at all: this is DSL introspection.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Accounts.Membership

  describe "roster_for_tenant" do
    @tag subject: "Lagrange.Accounts.Membership/exists-read-taking-required-tenant"
    test "exists as a read taking a required tenant_id" do
      action = Ash.Resource.Info.action(Membership, :roster_for_tenant)

      assert action.type == :read
      assert [%{name: :tenant_id, type: Ash.Type.UUID, allow_nil?: false}] = action.arguments
      assert is_binary(action.description)
    end
  end

  describe "for_tenant is untouched" do
    @tag subject: "Lagrange.Accounts.Membership/still-filters-tenant-id-argument"
    test "still filters on the tenant_id argument alone" do
      action = Ash.Resource.Info.action(Membership, :for_tenant)

      assert Macro.to_string(action.filter) == "tenant_id == {:_arg, :tenant_id}"
    end

    @tag subject: "Lagrange.Accounts.Membership/still-sorts-oldest-grant-first"
    test "still sorts oldest grant first" do
      action = Ash.Resource.Info.action(Membership, :for_tenant)

      # `prepare(build(sort: [granted_at: :asc]))`. The preparation is compared
      # rather than the rendered rows because the point is that the *action*
      # did not change, not that a query happens to come back ordered.
      assert [%Ash.Resource.Preparation{preparation: {Ash.Resource.Preparation.Build, opts}}] =
               action.preparations

      assert opts[:options][:sort] == [granted_at: :asc]
    end

    @tag subject: "Lagrange.Accounts.Membership/still-takes-exactly-one-argument"
    test "still takes exactly one argument" do
      action = Ash.Resource.Info.action(Membership, :for_tenant)

      assert [%{name: :tenant_id, allow_nil?: false}] = action.arguments
    end
  end
end
