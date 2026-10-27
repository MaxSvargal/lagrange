defmodule LagrangeTestKit.Storage do
  @moduledoc """
  A run's own storage folder under a suite's storage root (`testing/FR-065`).
  Folders are named `run-<os pid>-<suffix>`, like the run's database; every
  other entry under the root belongs to a run that is gone.
  """
  @moduledoc tier: :internal

  @doc """
  Removes every entry under `root` but the folders of live runs, then creates
  and returns this run's folder. A failed removal is left for the next run.
  """
  @spec provision(Path.t()) :: Path.t()
  def provision(root) do
    File.mkdir_p!(root)

    for name <- File.ls!(root), not live?(name), do: File.rm_rf(Path.join(root, name))

    suffix = Base.encode16(:crypto.strong_rand_bytes(4), case: :lower)
    folder = Path.join(root, "run-#{System.pid()}-#{suffix}")
    File.mkdir_p!(folder)
    folder
  end

  defp live?("run-" <> rest) do
    case Integer.parse(rest) do
      {pid, "-" <> _} -> LagrangeTestKit.Database.os_pid_alive?(pid)
      _ -> false
    end
  end

  defp live?(_name), do: false
end
