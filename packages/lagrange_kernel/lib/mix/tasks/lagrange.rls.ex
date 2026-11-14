defmodule Mix.Tasks.Lagrange.Rls do
  use Boundary, classify_to: Lagrange.Platform.RowLevelSecurity
  @shortdoc "Enables, disables or reports row-level security on the tenant tables"

  @moduledoc """
  Switches row-level security on every tenant table, or reports it
  (`platform/FR-078`):

      mix lagrange.rls --enable | --disable | --check

  `--check` exits non-zero when a tenant table has no derived policy, a
  derived policy names no tenant table, or no migration created a tenant
  table (`testing/FR-304`). `--disable` leaves a table that also carries a
  policy the platform does not own enforced, and names it
  (`platform/FR-248`). The release applies
  `config :lagrange_kernel, :row_level_security` after its migrations; set it
  too, or the next release reverts what this task switched.
  """
  @moduledoc tier: :public

  use Mix.Task

  alias Lagrange.Platform.RowLevelSecurity

  @requirements ["app.config"]

  @impl Mix.Task
  def run(args) do
    {opts, _rest} =
      OptionParser.parse!(args, strict: [enable: :boolean, disable: :boolean, check: :boolean])

    {:ok, _, _} =
      Ecto.Migrator.with_repo(Lagrange.Platform.Release.repo(), fn repo ->
        case opts do
          [enable: true] -> report(RowLevelSecurity.enable(repo), "enabled", repo)
          [disable: true] -> disable(repo)
          [check: true] -> check(repo)
          _other -> Mix.raise("usage: mix lagrange.rls --enable | --disable | --check")
        end
      end)

    :ok
  end

  defp report(:ok, word, repo) do
    Mix.shell().info(
      "row-level security #{word} on #{map_size(RowLevelSecurity.status(repo))} tenant tables"
    )
  end

  defp disable(repo) do
    kept = RowLevelSecurity.kept(repo)
    :ok = RowLevelSecurity.disable(repo)
    off = map_size(RowLevelSecurity.status(repo)) - length(kept)

    Mix.shell().info(
      "row-level security disabled on #{off} tenant tables" <>
        if(kept == [],
          do: "",
          else:
            "; kept on #{Enum.join(kept, ", ")}, which carry a policy the platform does not own"
        )
    )
  end

  defp check(repo) do
    for {table, on} <- Enum.sort(RowLevelSecurity.status(repo)),
        do: Mix.shell().info("#{table}: #{if on, do: "enforced", else: "off"}")

    case RowLevelSecurity.coverage(repo) do
      %{missing: [], orphans: [], unmigrated: []} ->
        :ok

      %{missing: missing, orphans: orphans, unmigrated: unmigrated} ->
        Enum.each(missing, &Mix.shell().error("no policy on tenant table #{&1}"))
        Enum.each(orphans, &Mix.shell().error("policy #{&1}, which no tenant resource declares"))
        Enum.each(unmigrated, &Mix.shell().error("no migration creates tenant table #{&1}"))
        exit({:shutdown, 1})
    end
  end
end
