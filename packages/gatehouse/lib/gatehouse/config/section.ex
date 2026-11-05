defmodule Gatehouse.Config.Section do
  @moduledoc "A package that claims a key of `.gatehouse.exs` and validates its section."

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

  @optional_callbacks paths: 0, handback: 3
end
