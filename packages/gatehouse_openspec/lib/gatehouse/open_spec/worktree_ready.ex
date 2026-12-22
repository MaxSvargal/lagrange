defmodule Gatehouse.OpenSpec.WorktreeReady do
  @moduledoc """
  The lock and build part of a worktree's readiness (`coding-loop/FR-833`):
  the dependencies at `mix.lock` (`mix deps.loadpaths --no-compile`, which
  compiles nothing, fetched once with `mix deps.get` when they do not match)
  and the build's links into `deps/` whole (`Gatehouse.OpenSpec.Warm`), a dangling one
  first pointed at the worktree's own `deps/` (`Warm.relink/1`), a native
  dependency without its built library compiled once.
  A gate run (`coding-loop/FR-691`), a new lane, the lander's merge and
  rebase and a loop worktree's placement (`coding-loop/FR-832`) share it.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.{DepsCache, Warm}

  @env [{"MIX_ENV", "test"}]
  @tail 12

  @doc """
  `:ok`, or `{:refused, :not_ready, line}`. Options: `:cmd` (`fn argv, dir,
  env -> {output, status} end`, default `System.cmd/3`) and `:build`
  (default true; false checks the lock part alone, as a new lane and the
  lander do, `coding-loop/FR-832`).
  """
  @spec check(Path.t(), keyword()) :: :ok | {:refused, :not_ready, String.t()}
  def check(dir, opts \\ []) do
    run = opts[:cmd] || (&cmd/3)

    with :ok <- deps(dir, run),
         do: if(Keyword.get(opts, :build, true), do: build(dir, run), else: :ok)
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
         "dependencies do not match mix.lock after one mix deps.get:\n" <> tail(out)}
    end
  end

  defp loadpaths(dir, run), do: run.(["mix", "deps.loadpaths", "--no-compile"], dir, @env)

  defp build(dir, run) do
    Warm.relink(dir)

    with [_ | _] = findings <- Warm.check(dir),
         [_ | _] = left <- rebuilt(dir, run, findings) do
      {:refused, :not_ready, Enum.join(Warm.describe(left), "\n")}
    else
      [] -> :ok
    end
  end

  defp rebuilt(dir, run, findings) do
    case for(%{kind: :no_shared_object, fix: fix} <- findings, do: String.split(fix)) do
      [] ->
        findings

      fixes ->
        DepsCache.own(dir)
        Enum.each(fixes, &run.(&1, dir, @env))
        Warm.check(dir)
    end
  end

  defp cmd([exe | args], dir, env),
    do: System.cmd(exe, args, cd: dir, env: env, stderr_to_stdout: true)

  defp tail(out),
    do:
      out |> String.trim_trailing() |> String.split("\n") |> Enum.take(-@tail) |> Enum.join("\n")
end
