defmodule Mix.Tasks.Gatehouse.Hotfix.Land do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Lands the checked-out hotfix branch on REMOTE/main without the gates"
  @moduledoc """
  Lands the checked-out branch on REMOTE's `main` through `Gatehouse.HotfixLand`,
  one line per step, and ends with `landed OLD..NEW`; `NOT-FF` means run it again.

      mix gatehouse.hotfix.land
      mix gatehouse.hotfix.land --remote server --tests test/a_test.exs,test/b_test.exs
      mix gatehouse.hotfix.land --run-tests --dry-run

  It runs in the `test` environment unless `MIX_ENV` names another, so a
  product whose gate code names test-only modules compiles (`landing/FR-008`).
  REMOTE defaults to `deploy_remote` in `ops/host.exs`, else the remote `main`
  tracks, else `origin`. No test runs unless `--run-tests` (the files the diff
  reaches) or `--tests` (those and the root-relative files it names) asks;
  `--dry-run` stops before the push. A failed step exits with its status: 3
  dirty or on main, 7 fetch, 9 conflict, 10 compile, 11 not a fast-forward,
  12 tests, 13 rehearsal, 15 tree_check, 14 push, 16 static (the merged tree
  does not parse, compile, format or pass credo; `--skip-tests` skips tests only),
  17 ash_sections (the regenerated Ash sections could not be written or committed).
  """
  use Mix.Task

  alias Gatehouse.HotfixLand

  @impl Mix.Task
  def run(argv) do
    if System.get_env("MIX_ENV") in [nil, ""], do: Mix.env(:test)

    with {:ok, opts} <- HotfixLand.parse(argv),
         :ok <- HotfixLand.run(Gatehouse.Config.root(), opts) do
      :ok
    else
      {:error, status} when is_integer(status) -> exit({:shutdown, status})
      {:error, usage} -> Mix.raise(usage)
    end
  end
end
