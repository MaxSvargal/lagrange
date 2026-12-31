defmodule Gatehouse.Config.Section do
  @moduledoc """
  A package that claims a key of `.gatehouse.exs` and validates its section,
  or supplies defaults for other sections.
  """

  @callback key() :: atom()
  @callback validate(keyword()) :: keyword()

  @doc "The keys under `key/0`, as key paths, whose values name files `Gatehouse.DeadPaths` checks."
  @callback paths() :: [[atom()]]

  @doc """
  Runs on the hand-back's trial merge at `merged`, for the lane at `root`
  merging `base`, before its checks (`testing/FR-1034`). `{:renumbered, text}`
  says it committed to the lane, and the trial starts again.
  """
  @callback handback(merged :: Path.t(), root :: Path.t(), base :: String.t()) ::
              :ok | {:renumbered, String.t()} | {:error, String.t()}

  @doc """
  Claims `change` for `branch` before the lane start command adds the
  lane's worktree at `root` (`coding-loop/FR-403`): the section that holds
  the claims answers in place of the plain ref claim, `{:error, text}` when
  the lane may not start and no claim was left.
  """
  @callback lane_claim(root :: Path.t(), change :: String.t(), branch :: String.t()) ::
              :ok | {:error, String.t()}

  @doc """
  The changes the host's lane queue names for the lane `name`, which the lane
  start command claims with its own (`coding-loop/FR-403`): `{:error, text}`
  when a row names one that `root` does not hold.
  """
  @callback lane_changes(root :: Path.t(), name :: String.t()) ::
              {:ok, [String.t()]} | {:error, String.t()}

  @doc """
  The tasks of `change` the loop runs or converged and `root`'s `tasks.md`
  leaves open, one line each (`CHANGE ID STATE`), which the lane start
  command writes to the lane's brief as the tasks the lane does not do.
  """
  @callback loop_tasks(root :: Path.t(), change :: String.t()) :: [String.t()]

  @doc """
  Gives the new lane worktree `dir` of checkout `root` its `deps/` and `_build/`
  from the host's warm build of the base (`coding-loop/FR-446`) before the lane
  start command's own copy from `root`: `true` when it did, which skips that copy.
  """
  @callback lane_build(root :: Path.t(), dir :: Path.t()) :: boolean()

  @doc """
  Sections of other keys this package supplies as defaults beneath
  `.gatehouse.exs`, merged key by key (`gates/FR-067`).
  """
  @callback defaults() :: keyword()

  @doc """
  The paths among `paths`, read-only paths the diff from `fork` under
  `root` changes, that the section's own tool wrote, which the `readonly`
  step passes (`verification/FR-9155`).
  """
  @callback readonly_written(root :: Path.t(), fork :: String.t(), paths :: [String.t()]) ::
              [String.t()]

  @doc """
  The test files, from `root`, that the tasks the lane ticked since `base` name, which
  `mix gatehouse.handback --quick --tests` runs (`gates/FR-2003`).
  """
  @callback task_tests(root :: Path.t(), base :: String.t()) :: [Path.t()]

  @optional_callbacks key: 0,
                      validate: 1,
                      paths: 0,
                      handback: 3,
                      lane_claim: 3,
                      lane_changes: 2,
                      loop_tasks: 2,
                      lane_build: 2,
                      defaults: 0,
                      readonly_written: 3,
                      task_tests: 2
end
