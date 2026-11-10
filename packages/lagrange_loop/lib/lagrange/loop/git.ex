defmodule Lagrange.Loop.Git do
  @moduledoc "The git commands the loop runs, each naming its checkout with `-C`."
  @moduledoc tier: :internal

  @runner_env [{"GATEHOUSE_ACTOR", "runner"}, {"GATEHOUSE_LOOP", "1"}]

  @doc "Runs git in `dir`; `{:ok, trimmed output}` or `{:error, {status, output}}`."
  @spec run(Path.t(), [String.t()], keyword()) ::
          {:ok, String.t()} | {:error, {integer(), String.t()}}
  def run(dir, args, opts \\ []) do
    env = Keyword.get(opts, :env, [])

    case System.cmd("git", ["-C", dir | args], env: env, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      {out, status} -> {:error, {status, out}}
    end
  end

  @doc "As `run/3`, raising on a failure."
  @spec run!(Path.t(), [String.t()], keyword()) :: String.t()
  def run!(dir, args, opts \\ []) do
    case run(dir, args, opts) do
      {:ok, out} -> out
      {:error, {status, out}} -> raise "git #{Enum.join(args, " ")} exited #{status}: #{out}"
    end
  end

  @doc "The environment of every commit the runner makes (`coding-loop/FR-007`)."
  @spec runner_env() :: [{String.t(), String.t()}]
  def runner_env, do: @runner_env

  @doc "The commit `ref` names in `dir`, or `nil`."
  @spec commit(Path.t(), String.t()) :: String.t() | nil
  def commit(dir, ref) do
    case run(dir, ["rev-parse", "--verify", "-q", ref <> "^{commit}"]) do
      {:ok, sha} -> sha
      {:error, _} -> nil
    end
  end

  @doc false
  @spec start_point(Path.t(), String.t(), [String.t()]) :: String.t()
  def start_point(dir, base, changes) do
    green = "origin/green"

    if base in ["main", "origin/main"] and commit(dir, "refs/remotes/" <> green) != nil and
         Enum.all?(changes, &same?(dir, green, base, Path.join("openspec/changes", &1))),
       do: green,
       else: base
  end

  defp same?(dir, a, b, path),
    do: match?({:ok, _}, run(dir, ["diff", "--quiet", a, b, "--", path]))

  @doc """
  Fetches the remote a base ref like `origin/main` names, when `dir`'s
  repository has it; a failed fetch leaves the local ref as it was.
  """
  @spec fetch_base(Path.t(), String.t()) :: :ok
  def fetch_base(dir, base) do
    with [remote, _branch] <- String.split(base, "/", parts: 2),
         {:ok, remotes} <- run(dir, ["remote"]),
         true <- remote in String.split(remotes, "\n", trim: true) do
      _ = run(dir, ["fetch", "-q", remote])
    end

    :ok
  end

  @doc "The paths the working tree of `dir` changes against HEAD, untracked ones included."
  @spec changed(Path.t()) :: [String.t()]
  def changed(dir) do
    dir
    |> run!(["status", "--porcelain", "--untracked-files=all"])
    |> String.split("\n", trim: true)
    |> Enum.map(fn line ->
      line |> String.slice(3..-1//1) |> String.split(" -> ") |> List.last()
    end)
  end
end
