defmodule Ops.Ship do
  @moduledoc """
  The orchestrator's landing through the push (`coding-loop/FR-256`):
  `Ops.Land`, then on its green result a fetch, the check that
  `origin/main` is an ancestor of the land tree's head, the atomic leased
  push of `HEAD` to `main` and `green` with ssh keepalives, `ls-remote` proof that origin's `main`
  is that head and, with a log path, one decisions row. The first failing
  step stops it with its fix, and nothing is pushed before every check
  passed.
  """

  @doc """
  Ships `branches` from checkout `root`. Options: those of `Ops.Land.run/3`,
  `:log` (a decisions TSV to append the row to) and `:land` (the landing
  function, default `&Ops.Land.run/3`).
  """
  @spec run(Path.t(), [String.t()], keyword()) :: {:ok, String.t()} | {:error, String.t()}
  def run(root, branches, opts \\ []) do
    land = opts[:land] || (&Ops.Land.run/3)
    dir = Ops.Land.dir(root, branches, opts)
    env = Ops.Land.env(opts)

    with {:ok, _push} <- land.(root, branches, opts),
         :ok <- git(dir, ["fetch", "origin"], env, "fetch origin"),
         {:ok, main} <- rev(dir, "origin/main", env),
         :ok <- ancestor(dir, env),
         {:ok, head} <- rev(dir, "HEAD", env),
         :ok <- git(dir, Ops.Land.push(dir, env), [Ops.Land.keepalive() | env], "push"),
         :ok <- confirm(dir, head, env),
         :ok <- log(opts[:log], root, branches, head, main) do
      Ops.Land.prune(root, branches)
      {:ok, head}
    end
  end

  defp ancestor(dir, env) do
    case Ops.Land.ancestor(dir, env) do
      :moved ->
        {:error,
         "origin/main moved after the gates; nothing pushed.\n" <>
           "fix: run this command again: the land tree merges origin/main and reruns the gates"}

      other ->
        other
    end
  end

  defp confirm(dir, head, env) do
    case cmd(dir, ["ls-remote", "origin", "refs/heads/main"], env) do
      {out, 0} ->
        case String.split(out) do
          [^head | _] ->
            :ok

          _ ->
            {:error,
             "pushed, but origin's main is not #{head}:\n#{String.trim(out)}\n" <>
               "fix: `git -C #{dir} fetch origin` and compare origin/main with HEAD"}
        end

      {out, _} ->
        {:error, "pushed, but ls-remote failed in #{dir}:\n" <> String.trim(out)}
    end
  end

  defp log(nil, _root, _branches, _head, _main), do: :ok

  defp log(path, root, branches, head, main) do
    row = [
      Date.to_iso8601(Date.utc_today()),
      "lagrange.ship",
      repo(root),
      "push main " <> head,
      "land " <> Enum.join(branches, " "),
      "prepush green; ls-remote origin main = " <> head,
      "git diff --binary #{head} #{main} | git apply --3way --index && " <>
        ~s(git commit -m "Undo push #{head}")
    ]

    case File.write(path, Enum.join(row, "\t") <> "\n", [:append]) do
      :ok -> :ok
      {:error, reason} -> {:error, "pushed #{head}, but #{path} was not written: #{reason}"}
    end
  end

  defp repo(root) do
    {common, 0} = cmd(root, ["rev-parse", "--path-format=absolute", "--git-common-dir"], [])
    common |> String.trim() |> Path.dirname() |> Path.basename()
  end

  defp rev(dir, ref, env) do
    case cmd(dir, ["rev-parse", "--verify", ref], env) do
      {out, 0} -> {:ok, String.trim(out)}
      {out, _} -> {:error, "no #{ref} in #{dir}:\n" <> String.trim(out)}
    end
  end

  defp git(dir, args, env, step) do
    case cmd(dir, args, env) do
      {_, 0} ->
        :ok

      {out, _} ->
        {:error,
         "#{step} failed in #{dir}; nothing pushed past this step:\n#{String.trim(out)}\n" <>
           "fix: resolve what it reports, then run this command again"}
    end
  end

  defp cmd(dir, args, env),
    do: System.cmd("git", ["-C", dir | args], env: env, stderr_to_stdout: true)
end
