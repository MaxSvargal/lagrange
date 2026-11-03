defmodule Gatehouse.Config.Section do
  @moduledoc "A package that claims a key of `.gatehouse.exs` and validates its section."

  @callback key() :: atom()
  @callback validate(keyword()) :: keyword()

  @doc "The keys under `key/0`, as key paths, whose values name files `Gatehouse.DeadPaths` checks."
  @callback paths() :: [[atom()]]

  @optional_callbacks paths: 0
end
