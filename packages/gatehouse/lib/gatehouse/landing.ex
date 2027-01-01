defmodule Gatehouse.Landing do
  @moduledoc """
  What must be green before `main` or `green` moves (`coding-loop/FR-10391`):
  `checks/2` runs the static steps of `Gatehouse.StaticCheck` on a landing's
  tree under `MIX_ENV=test` with the caller's other `MIX_*` unset, each finding located by `findings/2`,
  and refuses only the findings the base tip does not also have
  (`coding-loop/FR-10392`); `refusing/2` is that base-red rule. `guards/4`
  judges the range a landing pushes (`landing/FR-012`).
  """
  @moduledoc tier: :public

  alias Gatehouse.{MergeDrivers, StaticCheck}

  @unset ~w(MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_EXS)
  @located ~r{((?:[\w.@-]+/)*[\w.@-]+\.(?:exs?|heex|eex|ya?ml|json|md|tsv|sh|js|ts|css))\b:?(\d+)?}
  @failed ~r/^\s+\d+\) (test .+) \([\w.]+\)\s*\n\s+(\S+\.exs):\d+/m
  @ansi ~r/\e\[[0-9;]*m/

  @type finding() :: %{
          step: String.t(),
          file: String.t() | nil,
          line: pos_integer() | nil,
          message: String.t()
        }

  @doc """
  The findings of `step`'s red `output`: one per output line that names a
  file, `file:line` read from it, else one finding without a file holding
  the output's first line.
  """
  @spec findings(String.t(), String.t()) :: [finding()]
  def findings(step, output) do
    lines = output |> String.replace(@ansi, "") |> String.split("\n") |> Enum.map(&String.trim/1)

    located =
      for line <- lines, [_, file | rest] <- [Regex.run(@located, line)] do
        %{step: step, file: file, line: number(rest), message: line}
      end

    case Enum.uniq_by(located, &{&1.file, &1.line}) do
      [] -> [%{step: step, file: nil, line: nil, message: Enum.find(lines, "red", &(&1 != ""))}]
      found -> found
    end
  end

  defp number([n]) when n != "", do: String.to_integer(n)
  defp number(_), do: nil

  @doc """
  The findings among `findings` that refuse a landing. With `base:` (the
  base tip's findings) a finding the base has, by step, file and text with
  its numbers dropped, is the base's; without it, with `touched:` (the files
  the change wrote), a finding in a file the change left alone is.
  """
  @spec refusing([finding()], keyword()) :: [finding()]
  def refusing(findings, base: base) when is_list(base) do
    known = MapSet.new(base, &key/1)
    Enum.reject(findings, &MapSet.member?(known, key(&1)))
  end

  def refusing(findings, touched: touched) do
    Enum.reject(
      findings,
      &(is_binary(&1.file) and String.trim_leading(&1.file, "./") not in touched)
    )
  end

  defp key(f), do: {f.step, f.file, String.replace(f.message, ~r/\d+/, "")}

  @doc """
  The checks of the tree checked out at `worktree` against the base commit
  `base` of its repository: `{:ok, inherited}`, the base's own findings
  that did not refuse, `{:error, findings}`, or `{:lost, output}` when the
  steps gave no verdict on the tree or the base (`landing/FR-014`). The base's
  findings are read once per base commit, in a detached checkout, and kept
  under the common git directory.
  """
  @spec checks(Path.t(), String.t()) ::
          {:ok, [finding()]} | {:error, [finding()]} | {:lost, String.t()}
  def checks(worktree, base) do
    with [_ | _] = found <- static(worktree, Path.join(worktree, "deps")),
         known when is_list(known) <- base_findings(worktree, base) do
      case refusing(found, base: known) do
        [] -> {:ok, found}
        refused -> {:error, refused}
      end
    else
      [] -> {:ok, []}
      {:lost, out} -> {:lost, out}
    end
  end

  @doc """
  The `readonly` and `test_integrity` steps over the range from `base` to the
  head of `dir`, run by the executable `mix` as an agent's work whoever lands
  it (`landing/FR-012`): `:ok`, `{:error, text}`, a line per finding with
  its guard and path, or `{:lost, output}` without a verdict. The generated files
  stand as `base` holds them first (`Gatehouse.MergeDrivers.put_back/3`), so the
  caller runs their writers after it.
  """
  @spec guards(Path.t(), String.t(), String.t(), [{String.t(), String.t() | nil}]) ::
          :ok | {:error | :lost, String.t()}
  def guards(dir, base, mix, env) do
    with :ok <- MergeDrivers.put_back(dir, base, env), do: judge(dir, base, mix, env)
  end

  defp judge(dir, base, mix, env) do
    env =
      env
      |> List.keystore("GATEHOUSE_BASE", 0, {"GATEHOUSE_BASE", base})
      |> List.keystore("GATEHOUSE_ACTOR", 0, {"GATEHOUSE_ACTOR", "agent"})

    args = ["gatehouse.step", "readonly,test_integrity"]

    case System.cmd(mix, args, cd: dir, env: env, stderr_to_stdout: true) do
      {_out, 0} ->
        :ok

      {out, status} ->
        if StaticCheck.lost?(status), do: {:lost, out}, else: {:error, guard_lines(out)}
    end
  end

  # A step prints `NAME:` and its findings, `  PATH: WHAT`, then `NAME: blocked` and its fix.
  defp guard_lines(out) do
    {lines, _guard} =
      out
      |> String.replace(@ansi, "")
      |> String.split("\n")
      |> Enum.flat_map_reduce(nil, fn line, guard ->
        case Regex.run(~r/\A(?:(\w+):|  (\S.*?): (.+))\z/, line) do
          [_, name] ->
            {[], name}

          [_, "", path, what] when guard != nil ->
            {["#{guard}: #{path} needs a commit of the person: #{what}"], guard}

          _ ->
            {[], if(line =~ ~r/\A\w+: blocked/, do: nil, else: guard)}
        end
      end)

    if lines == [], do: String.trim(out), else: Enum.join(lines, "\n")
  end

  @doc """
  The test `files` over the tree at `worktree`, run by the executable `mix`:
  `{:ok, inherited}`, the failed tests that fail on the commit `base` too,
  `{:error, output}`, or `{:lost, output}` without a verdict (`landing/FR-016`).
  Only the files with a failure run on the base, in the checkout of `checks/2`.
  """
  @spec tests(Path.t(), String.t(), [Path.t()], String.t()) ::
          {:ok, [String.t()]} | {:error | :lost, String.t()}
  def tests(worktree, base, files, mix) do
    deps = Path.join(worktree, "deps")

    case run_tests(worktree, deps, files, mix) do
      {:red, [], out} -> {:error, out}
      {:red, failed, out} -> inherited(worktree, base, files, failed, out, deps, mix)
      :green -> {:ok, []}
      lost -> lost
    end
  end

  defp inherited(worktree, base, files, failed, out, deps, mix) do
    dir = base_tree(worktree, git!(worktree, ["rev-parse", base <> "^{commit}"]))
    red = for {file, _name} <- failed, uniq: true, do: file

    there =
      for file <- files,
          Enum.any?(red, &String.ends_with?(file, &1)),
          File.regular?(Path.join(dir, file)),
          do: file

    case if(there == [], do: :green, else: run_tests(dir, deps, there, mix)) do
      {:lost, out} ->
        {:lost, out}

      {:red, known, _out} ->
        if failed -- known == [], do: {:ok, Enum.map(failed, &label/1)}, else: {:error, out}

      :green ->
        {:error, out}
    end
  end

  defp label({file, name}), do: "#{file}: #{name}"

  # ExUnit names a failure on one line and its file and line on the next.
  defp run_tests(dir, deps, files, mix) do
    args = ["gatehouse.affected", "--files", Enum.join(files, ",")]
    {out, status} = System.cmd(mix, args, cd: dir, env: env(deps), stderr_to_stdout: true)

    cond do
      status == 0 ->
        :green

      StaticCheck.lost?(status) ->
        {:lost, out}

      true ->
        failed =
          for [_, name, file] <- Regex.scan(@failed, String.replace(out, @ansi, "")),
              uniq: true,
              do: {file, name}

        {:red, failed, out}
    end
  end

  defp static(dir, deps) do
    case StaticCheck.run(dir, env(deps)) do
      :ok -> []
      {:error, out} -> findings("static", out)
      {:lost, out} -> {:lost, out}
    end
  end

  defp base_findings(worktree, base) do
    sha = git!(worktree, ["rev-parse", base <> "^{commit}"])
    cache = Path.join([common(worktree), "gatehouse", "landing-base", sha])

    with {:ok, text} <- File.read(cache),
         {:ok, rows} <- JSON.decode(text) do
      for r <- rows,
          do: %{step: r["step"], file: r["file"], line: r["line"], message: r["message"]}
    else
      _ ->
        with found when is_list(found) <- on_base(worktree, sha) do
          File.mkdir_p!(Path.dirname(cache))
          Gatehouse.AtomicFile.write!(cache, JSON.encode!(found))
          found
        end
    end
  end

  defp on_base(worktree, sha),
    do: static(base_tree(worktree, sha), Path.join(worktree, "deps"))

  defp base_tree(worktree, sha) do
    dir = Path.join([common(worktree), "gatehouse", "landing-base-tree"])

    if File.dir?(dir),
      do: git!(dir, ["checkout", "-q", "--force", "--detach", sha]),
      else: git!(worktree, ["worktree", "add", "-q", "--detach", dir, sha])

    dir
  end

  defp env(deps) do
    [{"MIX_ENV", "test"} | for(n <- @unset, do: {n, nil})] ++
      if(File.dir?(deps), do: [{"MIX_DEPS_PATH", deps}], else: [])
  end

  defp common(dir), do: git!(dir, ["rev-parse", "--path-format=absolute", "--git-common-dir"])

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end
end
