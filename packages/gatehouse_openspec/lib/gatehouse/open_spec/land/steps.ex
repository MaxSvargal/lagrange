defmodule Gatehouse.OpenSpec.Land.Steps do
  @moduledoc """
  The steps of `lagrange-reviewer/references/landing.md` as functions
  (`coding-loop/FR-155`, design D3): the rebase of the lane on the base,
  the finish gate (`mix gatehouse.handback`, then `mix prepush` holding a
  heavy-run seat, `testing/FR-935`), one `--no-ff` merge naming the change,
  the tree check, the compare-and-swap of the base (`coding-loop/FR-032`)
  and the review note. Each returns `:ok` (or a value) or `{:error, step,
  finding}`. The finish gate's commands go through a step runner, `fn step,
  entry, lane -> :ok | {:error, finding} end`, so a test can stand in for
  them.
  """
  @moduledoc tier: :internal

  @unset ~w(MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_EXS)
  @runner_env [{"GATEHOUSE_ACTOR", "runner"}]
  @tail_lines 20

  @doc "The finish gate's steps, in order."
  @spec gate_steps() :: [atom()]
  def gate_steps, do: [:handback, :prepush]

  @doc "The default step runner: the real commands, run in the lane."
  @spec run_step(atom(), map(), Path.t()) :: :ok | {:error, String.t()}
  def run_step(:handback, _entry, lane), do: mix(lane, ["gatehouse.handback"])

  def run_step(:prepush, entry, lane) do
    Gatehouse.HeavyRun.hold("land #{entry["branch"]}", fn -> mix(lane, ["prepush"]) end)
  end

  defp mix(lane, args) do
    env = for(name <- @unset, do: {name, nil}) ++ @runner_env

    case System.cmd("mix", args, cd: lane, env: env, stderr_to_stdout: true) do
      {_, 0} -> :ok
      {out, _} -> {:error, tail(out)}
    end
  end

  defp tail(out) do
    out |> String.split("\n", trim: true) |> Enum.take(-@tail_lines) |> Enum.join("\n")
  end

  @doc "Checks that `lane` is a clean worktree on `branch`."
  @spec ready(Path.t() | nil, String.t()) :: :ok | {:error, String.t(), String.t()}
  def ready(lane, branch) do
    cond do
      not (is_binary(lane) and File.dir?(lane)) ->
        {:error, "lane", "no worktree at #{inspect(lane)} for #{branch}"}

      git(lane, ["symbolic-ref", "--short", "HEAD"]) != {:ok, branch} ->
        {:error, "lane", "#{lane} is not on #{branch}"}

      git(lane, ["status", "--porcelain", "--untracked-files=no"]) != {:ok, ""} ->
        {:error, "lane", "#{lane} has uncommitted changes to tracked files"}

      true ->
        :ok
    end
  end

  @doc "Rebases `lane` on commit `old` unless it already descends from it."
  @spec rebase(Path.t(), String.t()) :: :ok | {:error, String.t(), String.t()}
  def rebase(lane, old) do
    with {:error, _} <- git(lane, ["merge-base", "--is-ancestor", old, "HEAD"]) do
      case git(lane, ["rebase", "-q", old], env: @runner_env) do
        {:ok, _} ->
          :ok

        {:error, out} ->
          {:ok, files} = git(lane, ["diff", "--name-only", "--diff-filter=U"])
          _ = git(lane, ["rebase", "--abort"])

          named =
            if files == "",
              do: out,
              else: "conflicting files: " <> String.replace(files, "\n", ", ")

          {:error, "rebase", named}
      end
    else
      {:ok, _} -> :ok
    end
  end

  @doc "Runs the finish gate in `lane` through `runner`, stopping at the first red step."
  @spec gate(map(), Path.t(), function(), (atom() -> term())) ::
          :ok | {:error, String.t(), String.t()}
  def gate(entry, lane, runner, beat) do
    Enum.reduce_while(gate_steps(), :ok, fn step, :ok ->
      beat.(step)

      case runner.(step, entry, lane) do
        :ok -> {:cont, :ok}
        {:error, finding} -> {:halt, {:error, Atom.to_string(step), to_string(finding)}}
      end
    end)
  end

  @doc """
  Makes the merge commit of `branch` onto `old` in `lane` (detached at
  `old`, then back on `branch`) and checks that its tree is the graded
  head's tree: `{:ok, merge}`.
  """
  @spec merge(Path.t(), String.t(), String.t(), String.t()) ::
          {:ok, String.t()} | {:error, String.t(), String.t()}
  def merge(lane, branch, old, subject) do
    {:ok, _} = git(lane, ["switch", "-q", "--detach", old])

    result =
      case git(lane, ["merge", "-q", "--no-ff", "--no-edit", "-m", subject, branch],
             env: @runner_env
           ) do
        {:ok, _} ->
          {:ok, merge} = git(lane, ["rev-parse", "HEAD"])
          {:ok, tree} = git(lane, ["rev-parse", "HEAD^{tree}"])
          {:ok, graded} = git(lane, ["rev-parse", branch <> "^{tree}"])

          if tree == graded,
            do: {:ok, merge},
            else: {:error, "tree", "merge tree #{tree} is not the graded tree #{graded}"}

        {:error, out} ->
          _ = git(lane, ["merge", "--abort"])
          {:error, "merge", out}
      end

    _ = git(lane, ["switch", "-q", branch])
    result
  end

  @doc """
  Moves local branch `base` of `root`'s repository from `old` to `merge`:
  `git merge --ff-only` in the checkout that has it, else `git update-ref`
  with `old` as the expected value. `:moved` when the base is no longer at
  `old`.
  """
  @spec swap(Path.t(), String.t(), String.t(), String.t()) ::
          :ok | :moved | {:error, String.t(), String.t()}
  def swap(root, base, merge, old) do
    case checkout_of(root, base) do
      nil ->
        case git(root, ["update-ref", "refs/heads/" <> base, merge, old]) do
          {:ok, _} -> :ok
          {:error, _} -> :moved
        end

      checkout ->
        cond do
          git(checkout, ["rev-parse", "HEAD"]) != {:ok, old} ->
            :moved

          true ->
            case git(checkout, ["merge", "-q", "--ff-only", merge], env: @runner_env) do
              {:ok, _} -> :ok
              {:error, out} -> {:error, "swap", "#{checkout}: #{out}"}
            end
        end
    end
  end

  @doc "Writes the review note of `coding-loop/FR-043` on `merge` in `root`."
  @spec note(Path.t(), Path.t(), map(), String.t()) :: :ok | {:error, String.t(), String.t()}
  def note(root, dir, entry, merge) do
    {:ok, tree} = git(root, ["rev-parse", merge <> "^{tree}"])

    record = %{
      "change" => entry["change"],
      "merge" => merge,
      "tree" => tree,
      "blast_radius" => blast_radius(entry),
      "verdict" => "pass",
      "findings" => [],
      "decisions" => [],
      "verdict_record" => "present",
      "driver" => "lane"
    }

    file = Path.join(dir, "note.#{System.pid()}.json")
    File.write!(file, JSON.encode!(record))

    try do
      case git(root, ["notes", "--ref", "loop-review", "add", "-f", "-F", file, merge],
             env: @runner_env
           ) do
        {:ok, _} -> :ok
        {:error, out} -> {:error, "note", out}
      end
    after
      File.rm(file)
    end
  end

  defp blast_radius(%{"change" => change, "lane" => lane}) when is_binary(change) do
    file = Path.join([lane, "openspec", "changes", change, ".openspec.yaml"])

    with {:ok, text} <- File.read(file),
         {:ok, metadata} <- Gatehouse.OpenSpec.Metadata.parse(text) do
      Gatehouse.OpenSpec.Metadata.text(metadata, "blast_radius")
    else
      _ -> nil
    end
  end

  defp blast_radius(_entry), do: nil

  @doc "The checkout of `root`'s repository that has `branch` checked out, or nil."
  @spec checkout_of(Path.t(), String.t()) :: Path.t() | nil
  def checkout_of(root, branch) do
    {:ok, out} = git(root, ["worktree", "list", "--porcelain"])

    out
    |> String.split("\n\n", trim: true)
    |> Enum.find_value(fn block ->
      lines = String.split(block, "\n")

      if ("branch refs/heads/" <> branch) in lines do
        Enum.find_value(lines, fn
          "worktree " <> path -> path
          _ -> nil
        end)
      end
    end)
  end

  @doc "Runs git in `dir`: `{:ok, trimmed output}` or `{:error, output}`."
  @spec git(Path.t(), [String.t()], keyword()) :: {:ok, String.t()} | {:error, String.t()}
  def git(dir, args, opts \\ []) do
    case System.cmd("git", ["-C", dir | args], stderr_to_stdout: true, env: opts[:env] || []) do
      {out, 0} -> {:ok, String.trim(out)}
      {out, _} -> {:error, String.trim(out)}
    end
  end
end
