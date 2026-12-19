defmodule Gatehouse.Landing do
  @moduledoc """
  What must be green before `main` or `green` moves (`coding-loop/FR-10391`):
  `checks/2` runs the static steps of `Gatehouse.StaticCheck` on a landing's
  tree under `MIX_ENV=test` with the caller's other `MIX_*` unset, each finding located by `findings/2`,
  and refuses only the findings the base tip does not also have
  (`coding-loop/FR-10392`); `refusing/2` is that base-red rule.
  """
  @moduledoc tier: :public

  @unset ~w(MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_EXS)
  @located ~r{((?:[\w.@-]+/)*[\w.@-]+\.(?:exs?|heex|eex|ya?ml|json|md|tsv|sh|js|ts|css))\b:?(\d+)?}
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
  that did not refuse, or `{:error, findings}`. The base's findings are read
  once per base commit, in a detached checkout, and kept under the common
  git directory.
  """
  @spec checks(Path.t(), String.t()) :: {:ok, [finding()]} | {:error, [finding()]}
  def checks(worktree, base) do
    case static(worktree, Path.join(worktree, "deps")) do
      [] ->
        {:ok, []}

      found ->
        case refusing(found, base: base_findings(worktree, base)) do
          [] -> {:ok, found}
          refused -> {:error, refused}
        end
    end
  end

  defp static(dir, deps) do
    env =
      [{"MIX_ENV", "test"} | for(n <- @unset, do: {n, nil})] ++
        if(File.dir?(deps), do: [{"MIX_DEPS_PATH", deps}], else: [])

    with true <- File.exists?(Path.join(dir, "mix.exs")),
         {:error, out} <- Gatehouse.StaticCheck.run(dir, env) do
      findings("static", out)
    else
      _green_or_no_project -> []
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
        found = on_base(worktree, sha)
        File.mkdir_p!(Path.dirname(cache))
        Gatehouse.AtomicFile.write!(cache, JSON.encode!(found))
        found
    end
  end

  defp on_base(worktree, sha) do
    dir = Path.join([common(worktree), "gatehouse", "landing-base-tree"])

    if File.dir?(dir),
      do: git!(dir, ["checkout", "-q", "--force", "--detach", sha]),
      else: git!(worktree, ["worktree", "add", "-q", "--detach", dir, sha])

    static(dir, Path.join(worktree, "deps"))
  end

  defp common(dir), do: git!(dir, ["rev-parse", "--path-format=absolute", "--git-common-dir"])

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end
end
