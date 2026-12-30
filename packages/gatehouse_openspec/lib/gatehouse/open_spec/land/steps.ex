defmodule Gatehouse.OpenSpec.Land.Steps do
  @moduledoc """
  The steps of `lagrange-reviewer/references/landing.md` as functions
  (`coding-loop/FR-155`, design D3): the rebase of the lane on the base,
  the finish gate (`mix gatehouse.handback`, then `mix prepush` holding a
  heavy-run seat, `testing/FR-935`), one `--no-ff` merge naming the change,
  the tree check, the compare-and-swap of the base (`coding-loop/FR-032`)
  and the review note. Each returns `:ok` (or a value) or `{:error, step,
  finding}`. The finish gate's commands go through a step runner, `fn step,
  entry, lane -> :ok | {:error, finding} | {:wait, finding} end`, so a test
  can stand in for them. With `land: [proof: :remote]` in the lane's
  `.gatehouse.exs` the prepush runs on the repository's remote seats
  instead (`coding-loop/FR-682`): the host seats file's seats first, then
  the others, each in their order, `proof_attempts` rounds
  (default 5) `proof_retry_s` apart (default 60), and `{:wait, finding}`
  when no seat ran it; the `:land_proof` override of `Gatehouse.Config`
  (`seats:`, `start:`, `pause:`) stands in for the seats in a test.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.WorktreeReady

  @unset ~w(MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_EXS)
  @runner_env [{"GATEHOUSE_ACTOR", "runner"}]
  @tail_lines 20
  @progress ~r/^(Compiling \d+ files? \(|Compiling .+\(it's taking more than \d+s\)$|Generated \S+ app$|==> \S+$)/
  @missing_helper ~r{(/usr/local/bin/[\w.-]+|lagrange-[\w-]+)(?:: line \d+)?: (?:No such file or directory|not found|command not found)}

  @doc "The finish gate's steps, in order."
  @spec gate_steps() :: [atom()]
  def gate_steps, do: [:handback, :prepush]

  @doc "The default step runner: the real commands, run in the lane."
  @spec run_step(atom(), map(), Path.t()) :: :ok | {:error, String.t()} | {:wait, String.t()}
  def run_step(:handback, _entry, lane), do: mix(lane, ["gatehouse.handback"])

  def run_step(:prepush, entry, lane) do
    land = Gatehouse.Config.section(:land, lane)

    case Keyword.get(land, :proof, :local) do
      :remote ->
        remote_prepush(lane, land)

      :local ->
        Gatehouse.HeavyRun.hold("land #{entry["branch"]}", fn -> mix(lane, ["prepush"]) end)

      other ->
        {:error,
         "land: [proof: #{inspect(other)}] in .gatehouse.exs is neither :local nor :remote"}
    end
  end

  # The exits of a started remote run that say nothing of the lane: 75 the
  # run ended unread, 129 the host lost its client, 255 ssh lost the host.
  @unproven [75, 129, 255]
  @proof_attempts 5
  @proof_retry_s 60

  # `coding-loop/FR-682`: the lane's clean head goes to the remote seats,
  # the host seats file's first (S5); a refusal or an unproven exit passes
  # it to the next seat, a spent round pauses and tries the seats again, and
  # spent rounds are `{:wait, finding}`, the entry left queued.
  defp remote_prepush(lane, land) do
    seams = Gatehouse.Config.override(:land_proof) || []

    seats =
      Keyword.get_lazy(seams, :seats, fn ->
        Gatehouse.HeavyRun.Remote.seats(lane, host_first: true)
      end)

    start = Keyword.get(seams, :start, &Gatehouse.HeavyRun.Remote.start/3)
    pause = Keyword.get(seams, :pause, &Process.sleep/1)
    attempts = Keyword.get(land, :proof_attempts, @proof_attempts)
    retry_ms = Keyword.get(land, :proof_retry_s, @proof_retry_s) * 1_000

    if seats == [] do
      {:wait, "no remote seat is named for #{lane}"}
    else
      prove(seats, lane, start, fn -> pause.(retry_ms) end, attempts)
    end
  end

  defp prove(seats, lane, start, pause, left) do
    case round(seats, lane, start, []) do
      {:wait, _reasons} when left > 1 ->
        pause.()
        prove(seats, lane, start, pause, left - 1)

      {:wait, reasons} ->
        {:wait, "no seat proved the lane: " <> Enum.join(Enum.reverse(reasons), "; ")}

      result ->
        result
    end
  end

  defp round([], _lane, _start, reasons), do: {:wait, reasons}

  defp round([seat | rest], lane, start, reasons) do
    named = "#{seat.name} (#{seat.host})"

    case start.(seat, lane, "prepush") do
      {:ran, 0} ->
        :ok

      {:ran, status} when status in @unproven ->
        round(rest, lane, start, ["#{named}: exit #{status}" | reasons])

      {:ran, status} ->
        {:error, "prepush on #{named} exited #{status}"}

      {:refused, reason} ->
        round(rest, lane, start, ["#{named}: #{reason}" | reasons])
    end
  end

  defp mix(lane, args) do
    env = for(name <- @unset, do: {name, nil}) ++ @runner_env

    case System.cmd("mix", args, cd: lane, env: env, stderr_to_stdout: true) do
      {_, 0} -> :ok
      {out, _} -> failure(out)
    end
  end

  @doc """
  What a failed step's output `out` says (`coding-loop/FR-10240`): a missing
  host helper is `{:wait, finding}`, an environment fault the host's converge
  heals; otherwise `{:error, finding}`, its `gatehouse: red` verdict lines
  when it has any, else its last lines, progress lines never.
  """
  @spec failure(String.t()) :: {:error, String.t()} | {:wait, String.t()}
  def failure(out) do
    lines = out |> String.split("\n", trim: true) |> Enum.reject(&Regex.match?(@progress, &1))

    case {Regex.run(@missing_helper, out), Enum.filter(lines, &(&1 =~ ~r/^gatehouse: red /))} do
      {[_, helper | _], _} ->
        {:wait,
         "environment: the host helper #{helper} is missing; mix host.converge installs it"}

      {nil, reds} ->
        {:error, Enum.join(Enum.take(if(reds == [], do: lines, else: reds), -@tail_lines), "\n")}
    end
  end

  @doc """
  Runs `mix format` in `lane` and commits what it changed, so a format red
  never returns a branch (`coding-loop/FR-10240`).
  """
  @spec format(Path.t()) ::
          :ok | {:error, String.t(), String.t()} | {:wait, String.t(), String.t()}
  def format(lane) do
    with true <- File.exists?(Path.join(lane, "mix.exs")),
         :ok <- mix(lane, ["format"]),
         {:ok, changed} when changed != "" <-
           git(lane, ["status", "--porcelain", "--untracked-files=no"]),
         {:ok, _} <-
           git(
             lane,
             ["commit", "-q", "-a", "-m", "Format the landing", "--trailer", "Loop-Run: land"],
             env: @runner_env
           ) do
      :ok
    else
      {:error, out} -> {:error, "format", out}
      {:wait, finding} -> {:wait, "format", finding}
      _formatted -> :ok
    end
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

  @doc """
  Whether `lane`'s HEAD descends from commit `old` and holds no commit of its
  own whose patch id `old` already has since the branch's first own commit
  (`coding-loop/FR-10454`).
  """
  @spec rebased?(Path.t(), String.t()) :: boolean()
  def rebased?(lane, old) do
    with {:ok, _} <- git(lane, ["merge-base", "--is-ancestor", old, "HEAD"]),
         {:ok, own} <- git(lane, ["rev-list", "--no-merges", "--reverse", old <> "..HEAD"]) do
      case String.split(own, "\n", trim: true) do
        [] ->
          true

        [first | _] ->
          MapSet.disjoint?(
            patch_ids(lane, old <> "..HEAD"),
            patch_ids(lane, first <> "^.." <> old)
          )
      end
    else
      {:error, _} -> false
    end
  end

  defp patch_ids(lane, range) do
    {out, _} =
      System.cmd(
        "sh",
        ["-c", ~s(git log -p --no-merges "$1" | git patch-id --stable), "sh", range],
        cd: lane,
        stderr_to_stdout: false
      )

    for line <- String.split(out, "\n", trim: true),
        into: MapSet.new(),
        do: hd(String.split(line))
  end

  @doc """
  Rebases `lane` on commit `old` unless `rebased?/2` holds; the rebase drops
  each commit whose patch `old` already has. A
  rebase that changed `mix.lock` checks the lane's dependencies
  (`coding-loop/FR-832`), `{:wait, "rebase", finding}` when a fetch does
  not mend them.
  """
  @spec rebase(Path.t(), String.t()) ::
          :ok | {:error, String.t(), String.t()} | {:wait, String.t(), String.t()}
  def rebase(lane, old) do
    if rebased?(lane, old) do
      :ok
    else
      {:ok, before} = git(lane, ["rev-parse", "HEAD"])

      with {:error, out} <-
             git(lane, ["rebase", "-q", "--force-rebase", old], env: @runner_env),
           {:conflict, files} <- resolve_archived(lane) do
        _ = git(lane, ["rebase", "--abort"])

        named =
          if files == [],
            do: out,
            else: "conflicting files: " <> Enum.join(files, ", ")

        {:error, "rebase", named}
      else
        _rebased -> ready(lane, before, "HEAD", "rebase")
      end
    end
  end

  @doc """
  Goes on with the stopped rebase in `dir` while every conflicting file is an
  archived change's `tasks.md`, taking the base's side of each
  (`coding-loop/FR-10240`): `:ok` once the rebase ends, else `{:conflict,
  files}` with the rebase still stopped.
  """
  @spec resolve_archived(Path.t()) :: :ok | {:conflict, [String.t()]}
  def resolve_archived(dir) do
    {:ok, out} = git(dir, ["diff", "--name-only", "--diff-filter=U"])
    files = String.split(out, "\n", trim: true)

    cond do
      not rebasing?(dir) ->
        :ok

      files != [] and Enum.all?(files, &archived_tasks?/1) ->
        {:ok, _} = git(dir, ["checkout", "--ours", "--" | files])
        {:ok, _} = git(dir, ["add", "--" | files])

        case git(dir, ["rebase", "--continue"], env: [{"GIT_EDITOR", "true"} | @runner_env]) do
          {:ok, _} -> resolve_archived(dir)
          {:error, _} -> if rebasing?(dir), do: {:conflict, unmerged(dir)}, else: :ok
        end

      true ->
        {:conflict, files}
    end
  end

  defp unmerged(dir) do
    {:ok, out} = git(dir, ["diff", "--name-only", "--diff-filter=U"])
    String.split(out, "\n", trim: true)
  end

  defp rebasing?(dir) do
    Enum.any?(["rebase-merge", "rebase-apply"], fn name ->
      {:ok, path} = git(dir, ["rev-parse", "--git-path", name])
      File.dir?(Path.expand(path, dir))
    end)
  end

  defp archived_tasks?(file),
    do:
      String.starts_with?(file, "openspec/changes/archive/") and Path.basename(file) == "tasks.md"

  @doc """
  Judges the messages of the commits `old..HEAD` of `lane` (`verification/FR-1426`):
  merges and fixups included, whatever the product's text settings. `{:error, "messages",
  finding}` names each sha and line, and no finish gate step runs after it.
  """
  @spec messages(Path.t(), String.t()) :: :ok | {:error, String.t(), String.t()}
  def messages(lane, old) do
    case Gatehouse.MessageCheck.range(lane, old <> "..HEAD") do
      :ok -> :ok
      {:error, found} -> {:error, "messages", Gatehouse.MessageCheck.format(found)}
    end
  end

  @doc """
  `Gatehouse.Landing.checks/2` on `lane` against `old` (`coding-loop/FR-10391`):
  `{:error, "static", finding}` holds each finding the base does not have.
  """
  @spec landing(Path.t(), String.t()) :: :ok | {:error, String.t(), String.t()}
  def landing(lane, old) do
    case Gatehouse.Landing.checks(lane, old) do
      {:ok, _inherited} -> :ok
      {:error, found} -> {:error, "static", Enum.map_join(found, "\n", & &1.message)}
      {:lost, out} -> {:error, "static", out}
    end
  end

  @doc """
  Runs the finish gate in `lane` through `runner`, stopping at the first red
  step, or at the first step that could not run yet (`{:wait, step,
  finding}`, `coding-loop/FR-682`).
  """
  @spec gate(map(), Path.t(), function(), (atom() -> term())) ::
          :ok | {:error, String.t(), String.t()} | {:wait, String.t(), String.t()}
  def gate(entry, lane, runner, beat) do
    Enum.reduce_while(gate_steps(), :ok, fn step, :ok ->
      beat.(step)

      case runner.(step, entry, lane) do
        :ok -> {:cont, :ok}
        {:error, finding} -> {:halt, {:error, Atom.to_string(step), to_string(finding)}}
        {:wait, finding} -> {:halt, {:wait, Atom.to_string(step), to_string(finding)}}
      end
    end)
  end

  @doc """
  Makes the merge commit of `branch` onto `old` in `lane` (detached at
  `old`, then back on `branch`) and checks that its tree is the graded
  head's tree: `{:ok, merge}`; a merge that changed `mix.lock` checks the lane's
  dependencies as `rebase/2` does (`coding-loop/FR-832`).
  """
  @spec merge(Path.t(), String.t(), String.t(), String.t()) ::
          {:ok, String.t()} | {:error, String.t(), String.t()} | {:wait, String.t(), String.t()}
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

    with {:ok, merge} <- result,
         :ok <- ready(lane, old, merge, "merge"),
         do: {:ok, merge}
  end

  # `coding-loop/FR-832`: a range that changed `mix.lock` leaves the lane's
  # dependencies checked, fetched once if they do not match; a fetch that
  # does not mend them holds the entry, the cause named.
  defp ready(lane, from, to, step) do
    case git(lane, ["diff", "--name-only", from, to, "--", "mix.lock"]) do
      {:ok, ""} ->
        :ok

      _changed ->
        case WorktreeReady.check(lane, cmd: Gatehouse.Config.override(:ready_cmd), build: false) do
          :ok -> :ok
          {:refused, :not_ready, line} -> {:wait, step, line}
        end
    end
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
