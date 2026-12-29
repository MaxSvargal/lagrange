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

  @doc """
  `{command, args}` that runs `argv` as the host account `account` through `lagrange-as`
  (`deployment/FR-076`), never `sudo -u`. `cfg`: `:helper`, and `:sudo` (`nil` runs the
  helper directly).
  """
  @spec as(String.t(), [String.t()], keyword()) :: {String.t(), [String.t()]}
  def as(account, argv, cfg \\ []) do
    helper = Keyword.get(cfg, :helper, "/usr/local/bin/lagrange-as")

    case Keyword.get(cfg, :sudo, "sudo") do
      nil -> {helper, [account | argv]}
      sudo -> {command(sudo), ["-n", helper, account | argv]}
    end
  end

  @doc """
  Whether the executable `name` (a name on `PATH` or a path) resolves, through its
  links, to `lagrange-mix` (`coding-loop/FR-1919`): every mix command it runs builds
  on a check host's seat, never here.
  """
  @spec seat_built?(String.t()) :: boolean()
  def seat_built?(name) do
    case System.find_executable(name) do
      nil -> false
      path -> Path.basename(resolved(path, 8)) == "lagrange-mix"
    end
  end

  defp resolved(path, 0), do: path

  defp resolved(path, hops) do
    case File.read_link(path) do
      {:ok, target} -> resolved(Path.expand(target, Path.dirname(path)), hops - 1)
      {:error, _} -> path
    end
  end
end
