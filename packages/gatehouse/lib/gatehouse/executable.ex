defmodule Gatehouse.Executable do
  @moduledoc """
  Where a command's executable lies on `PATH`, found once per name and
  `PATH` value. `System.cmd/3` with a bare name searches `PATH` on every
  call, and each entry it tries is a call to the node's one file server;
  writers that run git for every event or step queue there when they run
  side by side. A command run through `find/1` asks the file server once.
  """
  @moduledoc tier: :public

  @doc "The absolute path of `name` on the current `PATH`, or `nil` when it is not there."
  @spec find(String.t()) :: String.t() | nil
  def find(name) do
    key = {__MODULE__, name, System.get_env("PATH", "")}

    case :persistent_term.get(key, nil) do
      nil ->
        with path when is_binary(path) <- System.find_executable(name) do
          :persistent_term.put(key, path)
          path
        end

      path ->
        path
    end
  end

  @doc "The command to give `System.cmd/3` for `name`: its path from `find/1`, else `name` itself."
  @spec command(String.t()) :: String.t()
  def command(name), do: find(name) || name
end
