defmodule Lagrange.Loop.Ready do
  @moduledoc """
  A worktree's readiness before its gate run takes a seat
  (`coding-loop/FR-691`): the disk above the floor of the run's kind
  (`Gatehouse.Disk`), the dependencies at `mix.lock` (`mix deps.loadpaths
  --no-compile`, which compiles nothing) and the build's links into `deps/`
  whole (`Gatehouse.OpenSpec.Warm`). Dependencies that do not match are
  fetched once and checked again; any other gap refuses the run, its
  cause named.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Warm

  @env [{"MIX_ENV", "test"}]
  @tail 12

  @doc """
  `:ok`, or `{:refused, kind, line}` with `kind` `:disk` or `:not_ready`.
  Options: `:kind` (the disk floor's run kind, default `:precommit`),
  `:cmd` (`fn argv, dir, env -> {output, status} end`, default
  `System.cmd/3`) and `:free` (the free bytes, for a test).
  """
  @spec check(Path.t(), keyword()) :: :ok | {:refused, :disk | :not_ready, String.t()}
  def check(dir, opts \\ []) do
    run = opts[:cmd] || (&cmd/3)

    with :ok <- disk(dir, opts),
         :ok <- deps(dir, run) do
      build(dir)
    end
  end

  defp disk(dir, opts) do
    case Gatehouse.Disk.status(
           opts[:kind] || :precommit,
           Keyword.put(Keyword.take(opts, [:free]), :root, dir)
         ) do
      {:environment, :disk, line} -> {:refused, :disk, line}
      _ok_or_unreadable -> :ok
    end
  end

  defp deps(dir, run) do
    with {_, status} when status != 0 <- loadpaths(dir, run),
         {_, 0} <- run.(["mix", "deps.get"], dir, @env),
         {_, 0} <- loadpaths(dir, run) do
      :ok
    else
      {_, 0} ->
        :ok

      {out, _status} ->
        {:refused, :not_ready,
         "dependencies do not match mix.lock after one `mix deps.get`:\n" <> tail(out)}
    end
  end

  defp loadpaths(dir, run), do: run.(["mix", "deps.loadpaths", "--no-compile"], dir, @env)

  defp build(dir) do
    case Warm.check(dir) do
      [] -> :ok
      findings -> {:refused, :not_ready, Enum.join(Warm.describe(findings), "\n")}
    end
  end

  defp cmd([exe | args], dir, env),
    do: System.cmd(exe, args, cd: dir, env: env, stderr_to_stdout: true)

  defp tail(out),
    do:
      out |> String.trim_trailing() |> String.split("\n") |> Enum.take(-@tail) |> Enum.join("\n")
end
