defmodule Lagrange.Repo.Migrations.AttributeOrganizationsFoundedBeforeTheColumn do
  @moduledoc """
  Backfills `tenants.created_by_id` for rows that predate it (017 `FR-049`).

  ## Why a nullable column was not enough

  `20260821100242` added `created_by_id` and nothing filled it in, which leaves
  every organization created before that migration recorded as founded by
  **nobody**. Two consequences, both confirmed by reading the paths:

    * The bound is not retroactive. Every pre-existing row counts as nobody's,
      so an account already past `FR-049`'s bound — including the account in the
      security review's measurement, which made **20 organizations in 0.49 s** —
      gets a fresh allowance of five.

    * `Lagrange.Accounts.OrganizationCreation.observe/2` compares
      `created_by_id` against the caller. For a `nil` row that comparison is
      false for everybody, so the founder of a pre-existing organization who
      re-submits its name is told `:name_taken` **about their own
      organization** — the exact lie `created_by_id` was added to remove.

  ## The heuristic, stated as one

  The founder is taken to be the holder of the organization's **earliest
  membership**. That is exact for every organization this system can now
  produce: `FR-045` requires the founding grant to be part of creation, so the
  first membership is the founder's, and `Lagrange.Accounts.Invitation` cannot
  issue an invitation into an organization that has no member to issue it.

  ⚠️ It is a heuristic rather than a fact for anything provisioned by an
  operator and then granted to somebody, where it will name the first person let
  in rather than the operator. That is the correct answer to the question the
  column is asked — *whose allowance does this consume* — and the wrong answer
  to *who ran the provision*, which nothing asks.

  Rows with no memberships at all stay `NULL`, because there is nothing to infer
  from and inventing an owner is worse than admitting there is none. Those rows
  are `FR-052`'s territory: `Lagrange.Tenancy.Workers.TenancyReconciler` reports them and
  the name is reclaimable.

  ## On "there is no production data yet"

  There is none, and this migration is written **anyway**. The reason to write
  it down rather than skip it is that "no production data" is a claim about
  today that stops being true without anything failing, and a backfill that runs
  against an empty table costs one statement. Every developer and CI database
  that has run the previous implementation does hold such rows.
  """
  use Ecto.Migration

  def up do
    execute("""
    UPDATE tenants AS t
       SET created_by_id = first_member.user_id
      FROM (
        SELECT DISTINCT ON (tenant_id) tenant_id, user_id
          FROM memberships
         ORDER BY tenant_id, granted_at ASC, id ASC
      ) AS first_member
     WHERE first_member.tenant_id = t.id
       AND t.created_by_id IS NULL
    """)
  end

  # Irreversible on purpose. Rolling back cannot tell an attribution this
  # migration inferred from one a creation wrote, and clearing the column for
  # both would delete real data to undo a guess.
  def down, do: :ok
end
