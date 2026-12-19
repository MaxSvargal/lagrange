defmodule Lagrange.Loop.Preformat do
  @moduledoc """
  The pre-gate format of a coder turn (`coding-loop/FR-452`): `mix format`
  on the files the turn changed that the project's formatter inputs match,
  so a formatting slip never costs a gate run and a repair turn.

  The inputs are read from the worktree's `.formatter.exs` and those of its
  `subdirectories` without evaluating them: a file that is not a literal
  keyword list falls back to every `.ex`, `.exs` and `.heex` file. A worktree
  with no `.formatter.exs` has no inputs, as `mix format --check-formatted`
  checks nothing there, and runs no formatter.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Git

  @timeout_ms 120_000
  @fallback ["**/*.{ex,exs,heex}"]

  @typedoc "What one pre-format did: the files passed, those rewritten, and the exit (`\"timeout\"` past the bound)."
  @type t :: %{files: [String.t()], rewritten: [String.t()], exit: integer() | String.t()}

  @doc """
  Formats the files the turn changed in `dir` (`Lagrange.Loop.Git.changed/1`)
  that the formatter inputs match; nil when none match, so no `mix format`
  runs. Options: `:mix` (the executable, default the `mix` on the PATH),
  `:env` (added to the environment), `:timeout_ms` (default #{@timeout_ms}),
  past which the formatter is killed and the exit is `"timeout"`.
  """
  @spec run(Path.t(), keyword()) :: t() | nil
  def run(dir, opts \\ []) do
    case files(dir) do
      [] -> nil
      files -> format(dir, files, opts)
    end
  end

  @doc "The files the turn changed in `dir` that the formatter inputs match, sorted."
  @spec files(Path.t()) :: [String.t()]
  def files(dir) do
    case inputs(dir, "") do
      [] ->
        []

      globs ->
        regex = Gatehouse.Glob.to_regex(globs)

        dir
        |> Git.changed()
        |> Enum.filter(&(Regex.match?(regex, &1) and File.regular?(Path.join(dir, &1))))
        |> Enum.uniq()
        |> Enum.sort()
    end
  end

  # The input globs of the `.formatter.exs` at `prefix` under `dir`, made
  # relative to `dir`, and those of each of its subdirectories.
  defp inputs(dir, prefix) do
    case literal(Path.join([dir, prefix, ".formatter.exs"])) do
      :missing ->
        []

      :opaque ->
        Enum.map(@fallback, &under(prefix, &1))

      opts ->
        own = for glob <- List.wrap(opts[:inputs]), is_binary(glob), do: under(prefix, glob)

        subs =
          for glob <- List.wrap(opts[:subdirectories]),
              is_binary(glob),
              sub <- Path.wildcard(Path.join([dir, prefix, glob])),
              File.dir?(sub),
              do: Path.relative_to(sub, dir)

        own ++ Enum.flat_map(subs, &inputs(dir, &1))
    end
  end

  defp under("", glob), do: String.trim_leading(glob, "./")
  defp under(prefix, glob), do: Path.join(prefix, String.trim_leading(glob, "./"))

  # The keyword list a `.formatter.exs` holds, read as a literal: the
  # worktree is the coder's, so the runner never evaluates its code.
  defp literal(path) do
    with {:ok, text} <- File.read(path),
         {:ok, quoted} <- Code.string_to_quoted(text),
         true <- Macro.quoted_literal?(quoted),
         {opts, _} when is_list(opts) <- Code.eval_quoted(quoted),
         true <- Keyword.keyword?(opts) do
      opts
    else
      {:error, :enoent} -> :missing
      _ -> :opaque
    end
  end

  defp format(dir, files, opts) do
    before = Map.new(files, &{&1, digest(dir, &1)})
    exit = command(dir, files, opts)
    rewritten = for file <- files, digest(dir, file) != before[file], do: file
    %{files: files, rewritten: rewritten, exit: exit}
  end

  defp digest(dir, file) do
    case File.read(Path.join(dir, file)) do
      {:ok, bytes} -> :crypto.hash(:sha256, bytes)
      _ -> nil
    end
  end

  # `mix format FILE...` in `dir`; the exit status, `"timeout"` once the
  # bound passed and the formatter was killed, or `"no mix"`.
  defp command(dir, files, opts) do
    case opts[:mix] || System.find_executable("mix") do
      nil ->
        "no mix"

      mix ->
        env =
          for {key, value} <- Lagrange.Loop.SlotEnv.env(Keyword.get(opts, :env, [])),
              do: {String.to_charlist(key), if(value, do: String.to_charlist(value), else: false)}

        port =
          Port.open({:spawn_executable, mix}, [
            :binary,
            :exit_status,
            :stderr_to_stdout,
            args: ["format" | files],
            cd: dir,
            env: env
          ])

        await(
          port,
          System.monotonic_time(:millisecond) + Keyword.get(opts, :timeout_ms, @timeout_ms)
        )
    end
  end

  defp await(port, deadline) do
    left = max(deadline - System.monotonic_time(:millisecond), 0)

    receive do
      {^port, {:data, _output}} -> await(port, deadline)
      {^port, {:exit_status, status}} -> status
    after
      left ->
        with {:os_pid, pid} <- Port.info(port, :os_pid),
             do: System.cmd("kill", ["-KILL", Integer.to_string(pid)], stderr_to_stdout: true)

        Port.close(port)
        "timeout"
    end
  end
end
