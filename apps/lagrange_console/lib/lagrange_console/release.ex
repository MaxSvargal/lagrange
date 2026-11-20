defmodule LagrangeConsole.Release do
  @moduledoc """
  The console's release tasks, run from the built release with no Mix
  (`platform/FR-050`): `bin/lagrange_console eval 'LagrangeConsole.Release.migrate()'`.
  """

  @doc "Applies the platform's pending migrations; a failure raises, so `eval` exits non-zero."
  @spec migrate() :: :ok
  def migrate do
    case Lagrange.Platform.Release.migrate() do
      {:ok, applied} -> IO.puts("migrate: #{length(applied)} migration(s) applied")
      {:error, reason} -> raise "migrate failed: #{inspect(reason)}"
    end
  end
end
