defmodule Lagrange.Platform.RowLevelSecurity do
  use Lagrange.Boundary,
    top_level?: true,
    deps: [Lagrange.Tenancy],
    dirty_xrefs: [Lagrange.Platform.Release, Lagrange.Tenancy.Content]

  @moduledoc """
  Switches row-level security on the tenant tables and checks their policies
  (`platform/FR-078`, `testing/FR-304`).

  The policies come with the migrations; `config :lagrange_kernel,
  :row_level_security` decides whether the tables enforce them, and `apply/1`,
  run after the release's migrations, makes the database match it.
  """

  require Logger

  alias Lagrange.Resource.RowLevelSecurity, as: Policy

  @type coverage :: %{
          missing: [String.t()],
          orphans: [String.t()],
          unmigrated: [String.t()]
        }

  @doc """
  The table of every resource of the configured domains that carries the
  derived policy, sorted (`platform/FR-248`).
  """
  @spec tables() :: [String.t()]
  def tables do
    Lagrange.Tenancy.Content.all_resources()
    |> Enum.filter(&policy?/1)
    |> Enum.map(&AshPostgres.DataLayer.Info.table/1)
    |> Enum.uniq()
    |> Enum.sort()
  end

  @doc false
  @spec tables(module()) :: [String.t()]
  def tables(repo) do
    %{rows: rows} =
      repo.query!(
        "SELECT relname FROM pg_class WHERE relnamespace = 'public'::regnamespace " <>
          "AND relkind IN ('r', 'p') AND relname = ANY($1)",
        [tables()]
      )

    rows |> List.flatten() |> Enum.sort()
  end

  @doc "Enables or disables enforcement on every tenant table as the switch says."
  @spec apply(module()) :: :ok
  def apply(repo) do
    if Policy.enabled?(), do: enable(repo), else: disable(repo)
  end

  @doc "Enables and forces row-level security on every tenant table."
  @spec enable(module(), [String.t()] | nil) :: :ok
  def enable(repo, tables \\ nil) do
    alter(repo, tables || tables(repo), "ENABLE ROW LEVEL SECURITY, FORCE ROW LEVEL SECURITY")
  end

  @doc """
  Disables row-level security on every tenant table whose policies are all
  the platform's; the policies stay. A table that also carries a policy the
  platform does not own, a product's own barrier, keeps its flags, and a
  warning names it (`platform/FR-248`).
  """
  @spec disable(module(), [String.t()] | nil) :: :ok
  def disable(repo, tables \\ nil) do
    tables = tables || tables(repo)
    kept = kept(repo, tables)

    for table <- kept do
      Logger.warning(
        ~s{row-level security kept on "#{table}": it carries a policy the platform does not own}
      )
    end

    alter(repo, tables -- kept, "NO FORCE ROW LEVEL SECURITY, DISABLE ROW LEVEL SECURITY")
  end

  @doc """
  The tenant tables among `tables` (every tenant table by default) that
  carry a policy the platform does not own, which `disable/2` leaves enforced.
  """
  @spec kept(module(), [String.t()] | nil) :: [String.t()]
  def kept(repo, tables \\ nil) do
    %{rows: rows} =
      repo.query!(
        "SELECT DISTINCT tablename FROM pg_policies WHERE schemaname = 'public' " <>
          "AND tablename = ANY($1) AND policyname <> ALL($2) ORDER BY tablename",
        [tables || tables(repo), Policy.policies()]
      )

    List.flatten(rows)
  end

  @doc "Each tenant table and whether it enforces its policy."
  @spec status(module()) :: %{String.t() => boolean()}
  def status(repo) do
    %{rows: rows} =
      repo.query!(
        "SELECT relname, relrowsecurity AND relforcerowsecurity FROM pg_class " <>
          "WHERE relnamespace = 'public'::regnamespace AND relname = ANY($1)",
        [tables()]
      )

    Map.new(rows, fn [table, on] -> {table, on} end)
  end

  @doc """
  The tenant tables with no derived policy in the database, the derived
  policies on tables no tenant resource declares, and the tenant tables no
  migration created.
  """
  @spec coverage(module()) :: coverage()
  def coverage(repo) do
    %{rows: rows} =
      repo.query!(
        "SELECT tablename FROM pg_policies WHERE schemaname = 'public' AND policyname = $1",
        [Policy.policy()]
      )

    present = MapSet.new(rows, &hd/1)
    declared = MapSet.new(tables())
    migrated = MapSet.new(tables(repo))

    %{
      missing: migrated |> MapSet.difference(present) |> Enum.sort(),
      orphans:
        present
        |> MapSet.difference(declared)
        |> Enum.map(&"#{Policy.policy()} on #{&1}")
        |> Enum.sort(),
      unmigrated: declared |> MapSet.difference(migrated) |> Enum.sort()
    }
  end

  defp policy?(resource) do
    AshPostgres.DataLayer.Info.table(resource) &&
      Enum.any?(
        AshPostgres.DataLayer.Info.custom_statements(resource),
        &(&1.name == Policy.statement())
      )
  end

  defp alter(repo, tables, clause) do
    Enum.each(tables, &repo.query!(~s{ALTER TABLE "#{&1}" #{clause}}))
  end
end
