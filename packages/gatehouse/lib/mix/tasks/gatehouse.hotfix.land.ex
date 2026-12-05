defmodule Mix.Tasks.Gatehouse.Hotfix.Land do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Lands the checked-out hotfix branch on REMOTE/main without the gates"
  @moduledoc """
  Lands the checked-out branch on REMOTE's `main` through `Gatehouse.HotfixLand`,
  one line per step, and ends with `landed OLD..NEW`; `NOT-FF` means run it again.

      mix gatehouse.hotfix.land
      mix gatehouse.hotfix.land --remote server --tests test/a_test.exs,test/b_test.exs
      mix gatehouse.hotfix.land --skip-tests --dry-run

  REMOTE defaults to `deploy_remote` in `ops/host.exs`, else the remote `main`
  tracks, else `origin`. `--tests` adds root-relative files to the selection,
  `--skip-tests` runs none, `--dry-run` stops before the push. A failed step
  exits with its status: 3 dirty or on main, 7 fetch, 9 conflict, 10 compile,
  11 not a fast-forward, 12 tests, 13 rehearsal, 14 push.
  """
  use Mix.Task

  alias Gatehouse.HotfixLand

  @impl Mix.Task
  def run(argv) do
    with {:ok, opts} <- HotfixLand.parse(argv),
         :ok <- HotfixLand.run(Gatehouse.Config.root(), opts) do
      :ok
    else
      {:error, status} when is_integer(status) -> exit({:shutdown, status})
      {:error, usage} -> Mix.raise(usage)
    end
  end
end
