defmodule Lagrange.Loop.Finish do
  @moduledoc """
  The steps of a converged change's finish that need no agent
  (`coding-loop/FR-020`): the radius's `finish:` commands, the reviewer's
  prompt (`coding-loop/FR-019`), the archive and lock commit, and the
  repair task that carries findings back to a coder.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{DesignChecklist, Git, Prompt}

  @diff_bytes 24_000
  @stat_files 80
  @left_out ~w(**/*.lock **/*.po **/*.pot **/package-lock.json)
  @library ~r{(^|/)lib/.+\.ex$}

  @doc """
  Runs the `finish:` commands `config` names for `radius` in `worktree`.
  One finding per failed command, with its tail of output.
  """
  @spec commands(Path.t(), keyword(), atom()) :: [map()]
  def commands(worktree, config, radius) do
    for cmd <- List.wrap((config[:finish] || [])[radius]),
        {out, status} =
          Lagrange.Loop.Spawn.cmd("sh", ["-c", cmd],
            cd: worktree,
            stderr_to_stdout: true,
            deadline: 3_600_000
          ),
        status != 0 do
      finding(
        "finish: [#{radius}:] `#{cmd}` exited #{status}: " <> String.slice(out, -2000, 2000)
      )
    end
  end

  @doc "The library files the diff against `base` adds or changes (`coding-loop/FR-10143`)."
  @spec library_files(Path.t(), String.t()) :: [String.t()]
  def library_files(worktree, base) do
    worktree
    |> Git.run!(["diff", "--name-only", "--diff-filter=d", base <> "...HEAD"])
    |> String.split("\n", trim: true)
    |> Enum.filter(&(&1 =~ @library))
  end

  @doc """
  The globs a review of `worktree` leaves out: lock and translation files, and the files the
  repository names as generated (its `generated:` rows, its obligation lock and archive index).
  """
  @spec left_out(Path.t()) :: [String.t()]
  def left_out(worktree) do
    @left_out ++
      Map.keys(generated(worktree)) ++ Enum.map(Gatehouse.Generated.rows(worktree), & &1.glob)
  end

  @doc """
  The reviewer's prompt for `change` in `worktree`, with the diff and its stat against `base`:
  lock, translation and generated files left out, the diff cut at #{@diff_bytes} bytes and the
  stat at #{@stat_files} files, the others counted by directory. The coding rules it names are
  CLAUDE.md and the docs the product's `coder_rules` name.
  """
  @spec prompt(Path.t(), String.t(), String.t(), [{String.t(), String.t()}]) :: String.t()
  def prompt(worktree, change, base, coder_rules \\ []) do
    dir = "openspec/changes/#{change}"
    range = base <> "...HEAD"

    paths = ["--", "." | Enum.map(left_out(worktree), &(":(exclude,glob)" <> &1))]

    diff = Git.run!(worktree, ["diff", range | paths])

    stat =
      Git.run!(worktree, ["diff", "--stat=100", "--stat-count=#{@stat_files}", range | paths])

    names = worktree |> Git.run!(["diff", "--name-only", range | paths]) |> String.split("\n")

    """
    Review the finished change #{change} in #{worktree}.
    What was approved: #{dir}/proposal.md, #{dir}/design.md, #{dir}/tasks.md, #{dir}/specs/ and the change's contract, if it has one.
    Block on what the change gets wrong against them: a scenario not met, behaviour nobody approved, a test that does not test what it names.
    Block on code quality too (#{code_quality(worktree)}): work the database can do done in Elixir (a read then Enum.filter, count, sum or group_by, a loop of single reads or writes) where a filter, aggregate, calculation, bulk action, upsert or constraint fits; an unbounded read of a growing table on a command or tick path, or a new filter without its index; code an existing module, helper or DSL already gives, a near copy, dead code; a macro where a function fits. Give the smaller fix. Skip formatting; the gates own it.
    Check the diff against the product's coding rules (#{Enum.join(["CLAUDE.md" | rule_docs(coder_rules)], ", ")}) and the coder's code economy checklist: queries in the database, no database call inside a loop or an Enum callback, bounded reads of growing tables, aggregates, calculations and bulk actions over Elixir sums, reuse before writing, least code and no dead code; report each economy breach as a finding.
    Read in full each library file the stat lists; a pass with fewer reads than library files changed is taken as unknown (`coding-loop/FR-10143`).
    Name each finding with its file and line.
    #{DesignChecklist.prompt(DesignChecklist.subjects(worktree, change, base))}

    Files changed, lock, translation and generated files left out:

    #{stat}#{beyond(Enum.drop(names, @stat_files), worktree)}

    The diff against the base:

    #{Prompt.text(diff, @diff_bytes, "the changed files in #{worktree}")}
    """
  end

  defp beyond([], _worktree), do: ""

  defp beyond(files, worktree) do
    dirs =
      files
      |> Enum.frequencies_by(&Path.dirname/1)
      |> Enum.sort_by(fn {dir, n} -> {-n, dir} end)
      |> Enum.map(fn {dir, n} -> "#{dir}: #{n}" end)

    "\n#{length(files)} more changed files, by directory:\n" <>
      Prompt.bullets(dirs, "the directories of #{worktree}")
  end

  defp code_quality(worktree) do
    case Lagrange.Loop.Skills.resolve(worktree, "lagrange-reviewer") do
      {:ok, skill} ->
        "read `#{Path.relative_to(skill.dir, worktree)}/references/code-quality.md`"

      :error ->
        "skill lagrange-reviewer, references/code-quality.md"
    end
  end

  defp rule_docs(coder_rules) do
    coder_rules
    |> Enum.flat_map(fn {_name, fix} -> Regex.scan(~r{[\w./-]+\.md\b}, fix) end)
    |> Enum.map(&hd/1)
    |> Enum.uniq()
  end

  @doc """
  Archives `change` in `worktree` through `Gatehouse.OpenSpec.Archive`
  (`verification/FR-1291`, `verification/FR-1301`), runs the product's
  `steps` (`coding-loop/FR-270`), in one runner commit. A failure undoes
  the archive. Each `lessons:` entry of its contract appends a `guarded`
  ledger row (`verification/FR-1016`). `{:ok, sha}`, `{:error, findings}`, or
  `{:refused, tail}` when the commit is refused, undone, with the last 40
  lines of its output (`coding-loop/FR-642`). The commit runs no gate of the
  platform hook (`GATEHOUSE_IN_HOOK`), so it never waits on the heavy-run
  room: the landing after it is the gate, and its red is fixed forward.
  """
  @spec archive(Path.t(), String.t(), [String.t()]) ::
          {:ok, String.t()} | {:error, [map()]} | {:refused, String.t()}
  def archive(worktree, change, steps \\ []) do
    settings = Gatehouse.OpenSpec.settings(worktree)
    dir = Path.join(Gatehouse.OpenSpec.Tree.changes_dir(settings[:root]), change)
    guarded = Gatehouse.OpenSpec.Lessons.entries(worktree, dir)

    case Gatehouse.OpenSpec.Archive.run(worktree, change, env: Git.runner_env()) do
      :ok ->
        Gatehouse.Lessons.guard(worktree, guarded)

        case Enum.find_value(steps, &failed_step(worktree, &1)) do
          nil ->
            commit(worktree, change)

          finding ->
            undo(worktree)
            {:error, [finding]}
        end

      {:error, output} ->
        undo(worktree)
        {:error, [finding(output)]}
    end
  end

  defp commit(worktree, change) do
    with {:ok, _} <- Git.run(worktree, ["add", "-A"]),
         {:ok, staged} <-
           Git.run(worktree, [
             "diff",
             "--cached",
             "--name-only",
             "--no-renames",
             "--diff-filter=A"
           ]),
         nil <- build_output(String.split(staged, "\n", trim: true)),
         {:ok, _} <-
           Git.run(worktree, ["commit", "-q", "-m", archive_subject(change)],
             env: Git.runner_env() ++ [{"GATEHOUSE_IN_HOOK", "1"}]
           ) do
      {:ok, Git.run!(worktree, ["rev-parse", "HEAD"])}
    else
      {:error, {_status, out}} ->
        undo(worktree)
        {:refused, out |> String.split("\n") |> Enum.take(-40) |> Enum.join("\n")}

      %{step: "build_output"} = finding ->
        undo(worktree)
        {:error, [Map.put(finding, :blocking, true)]}
    end
  end

  defp failed_step(worktree, cmd) do
    case Lagrange.Loop.Spawn.cmd("sh", ["-c", cmd],
           cd: worktree,
           stderr_to_stdout: true,
           deadline: 3_600_000
         ) do
      {_, 0} ->
        nil

      {out, status} ->
        finding("archive: `#{cmd}` exited #{status}: " <> String.slice(out, -2000, 2000))
    end
  end

  defp undo(worktree) do
    _ = Git.run(worktree, ["reset", "-q"])
    _ = Git.run(worktree, ["checkout", "-q", "--", "."])
    _ = Git.run(worktree, ["clean", "-fdq"])
  end

  @doc """
  Leaves the base's conflicting hunks in `worktree` as a merge of `old` in
  progress, for a repair coder to resolve. The conflicted files' findings,
  or `:regenerated` when only generated files conflicted: they are written
  again by their writers and the merge is committed (`coding-loop/FR-1542`).
  `:rearchived` when a spec conflicted and `change`, rebased on `old` without its archive
  commit, archives again with `steps`.
  """
  @spec conflict(Path.t(), String.t(), String.t(), [String.t()]) ::
          [map()] | :regenerated | :rearchived
  def conflict(worktree, old, change, steps \\ []) do
    files = merge(worktree, old)
    generated = generated(worktree)

    cond do
      files != [] and Enum.all?(files, &Map.has_key?(generated, &1)) and
          regenerate(worktree, files, generated) == :ok ->
        :regenerated

      Enum.any?(files, &spec?(worktree, &1)) and rearchive(worktree, old, change, steps) == :ok ->
        :rearchived

      true ->
        for file <- files,
            do: %{finding("the base conflicts here; resolve the conflict markers") | file: file}
    end
  end

  defp merge(worktree, old) do
    _ = Git.run(worktree, ["merge", "--no-commit", "--no-ff", old], env: Git.runner_env())

    worktree
    |> Git.run!(["diff", "--name-only", "--diff-filter=U"])
    |> String.split("\n", trim: true)
  end

  defp spec?(worktree, file) do
    root = Gatehouse.OpenSpec.settings(worktree)[:root]
    String.starts_with?(file, Path.join(root, "specs") <> "/")
  end

  # The archive commit is dropped, the change's own commits replayed on `old`, and the
  # change archived there; a step that fails leaves the branch and the merge as they were.
  defp rearchive(worktree, old, change, steps) do
    head = Git.run!(worktree, ["rev-parse", "HEAD"])
    _ = Git.run(worktree, ["merge", "--abort"])

    with {:ok, commits} <-
           Git.run(worktree, ["log", "--format=%H %s", "#{old}..#{head}"]),
         [archived] <-
           for(
             line <- String.split(commits, "\n", trim: true),
             [sha, subject] = String.split(line, " ", parts: 2),
             subject == archive_subject(change),
             do: sha
           ),
         {:ok, _} <- replay(worktree, ["--onto", archived <> "^", archived]),
         {:ok, _} <- replay(worktree, [old]),
         {:ok, _} <- archive(worktree, change, steps) do
      :ok
    else
      _failed ->
        _ = Git.run(worktree, ["rebase", "--abort"])
        Git.run!(worktree, ["reset", "-q", "--hard", head])
        _ = merge(worktree, old)
        :error
    end
  end

  defp replay(worktree, args),
    do: Git.run(worktree, ["rebase", "-q" | args], env: Git.runner_env())

  defp archive_subject(change), do: "#{change}: archive"

  defp generated(worktree) do
    settings = Gatehouse.OpenSpec.settings(worktree)
    index = Gatehouse.OpenSpec.ArchiveIndex.path(worktree)
    writers = %{index => &Gatehouse.OpenSpec.ArchiveIndex.write/1}

    case settings[:lock] do
      lock when is_binary(lock) ->
        Map.put(writers, lock, &Gatehouse.OpenSpec.ObligationLock.write/1)

      _none ->
        writers
    end
  end

  defp regenerate(worktree, files, generated) do
    Enum.each(files, fn file -> generated[file].(worktree) end)

    with {:ok, _} <- Git.run(worktree, ["add", "--" | files]),
         {:ok, _} <- Git.run(worktree, ["commit", "-q", "--no-edit"], env: Git.runner_env()) do
      :ok
    else
      _refused -> :error
    end
  end

  @doc """
  Runs each of `commands` on the finish's rebased head in `worktree` and
  commits what they changed, before the landing gate grades it
  (`coding-loop/FR-1543`). `:ok`, or `{:error, :gate, findings}` naming the
  failed command.
  """
  @spec merged(Path.t(), [String.t()]) :: :ok | {:error, :gate, [map()]}
  def merged(_worktree, []), do: :ok

  def merged(worktree, commands) do
    case Enum.find_value(commands, &failed_merged(worktree, &1)) do
      nil -> commit_merged(worktree, commands)
      finding -> {:error, :gate, [finding]}
    end
  end

  defp failed_merged(worktree, cmd) do
    case Lagrange.Loop.Spawn.cmd("sh", ["-c", cmd],
           cd: worktree,
           stderr_to_stdout: true,
           deadline: 3_600_000
         ) do
      {_, 0} ->
        nil

      {out, status} ->
        finding("merged: `#{cmd}` exited #{status}: " <> String.slice(out, -2000, 2000))
    end
  end

  defp commit_merged(worktree, commands) do
    _ = Git.run(worktree, ["add", "-A"])

    case Git.run(worktree, ["diff", "--cached", "--quiet"]) do
      {:ok, _} ->
        :ok

      {:error, _} ->
        message = "Rerun the finish steps on the merged base\n\n" <> Enum.join(commands, "\n")

        case Git.run(worktree, ["commit", "-q", "-m", message], env: Git.runner_env()) do
          {:ok, _} ->
            :ok

          {:error, {_, out}} ->
            {:error, :gate, [finding("merged: the commit was refused: " <> out)]}
        end
    end
  end

  @doc "A synthetic task that hands `findings` of `kind` to a fresh coder of `change`."
  @spec repair_task(String.t(), atom(), [map()], non_neg_integer()) :: map()
  def repair_task(change, kind, findings, n) do
    text =
      "Repair change #{change} before it lands (#{kind}). Fix each finding and change nothing else:\n" <>
        String.trim_trailing(
          Prompt.bullets(Enum.map(findings, &place/1), "`mix lagrange.loop log`")
        ) <>
        moved(change, kind)

    recorded_repair(change, kind, "finish-#{n}", text)
  end

  defp moved(change, kind) when kind in [:archive, :gate] do
    "\n\nThe archive moves openspec/changes/#{change}/ to openspec/changes/archive/YYYY-MM-DD-#{change}/; " <>
      "a file under it must work from there, and a test the product's checks want promoted " <>
      "(testing/FR-080) moves to the live test it grades, with its ledger row."
  end

  defp moved(_change, :archive_ready) do
    "\n\nKey each unlinked scenario on the test that proves it, with the tag `tests: [key_tags:]` " <>
      "names (`@tag scenario: \"<id>\"` by default); where no test proves it, write that test."
  end

  defp moved(_change, _kind), do: ""

  @doc "The repair task `id` of `change` again, from its recorded `kind` and `text`."
  @spec recorded_repair(String.t(), atom(), String.t(), String.t()) :: map()
  def recorded_repair(change, kind, id, text) do
    %{
      id: id,
      change: change,
      text: text,
      estimate: nil,
      line: nil,
      paths: [],
      apps: [],
      repair: kind
    }
  end

  @build_dirs ["_build", "deps", "node_modules"]

  @doc """
  The one agent-owned finding naming each of `paths` under a `_build`, `deps`
  or `node_modules` directory at any depth or ending in `.beam`, or `nil`
  (`coding-loop/FR-643`).
  """
  @spec build_output([String.t()]) :: map() | nil
  def build_output(paths) do
    case Enum.filter(paths, &build_path?/1) do
      [] ->
        nil

      built ->
        %{
          step: "build_output",
          file: nil,
          line: nil,
          message: "build output in the commit: " <> Enum.join(built, ", "),
          fix: "delete these paths and ignore them; commit sources only",
          owner: :agent
        }
    end
  end

  defp build_path?(path) do
    String.ends_with?(path, ".beam") or
      Enum.any?(path |> Path.split() |> Enum.drop(-1), &(&1 in @build_dirs))
  end

  @doc """
  The one agent-owned finding naming each scenario of `change`'s spec deltas
  in `worktree` that no test is keyed by, or `nil`; a tree with no test
  directory reads nothing (`coding-loop/FR-644`).
  """
  @spec unkeyed(Path.t(), String.t()) :: map() | nil
  def unkeyed(worktree, change) do
    settings = Gatehouse.OpenSpec.settings(worktree)
    dir = Path.join([worktree, Gatehouse.OpenSpec.Tree.changes_dir(settings[:root]), change])

    ids =
      for file <- Path.wildcard(Path.join(dir, "specs/**/spec.md")),
          id <- Gatehouse.OpenSpec.Ids.scenario_ids(File.read!(file)),
          uniq: true,
          do: id

    unkeyed =
      if ids == [] or Gatehouse.OpenSpec.ScenarioLinks.app_dirs(worktree, settings) == [],
        do: [],
        else:
          for({id, []} <- Gatehouse.OpenSpec.ScenarioLinks.linking_tests(worktree, ids), do: id)

    if unkeyed != [] do
      %{
        step: "unkeyed_scenarios",
        file: nil,
        line: nil,
        message: "no test is keyed by " <> Enum.join(Enum.sort(unkeyed), ", "),
        fix: "tag a test with each id, @tag scenario: \"ID\"",
        owner: :agent
      }
    end
  end

  @doc "The paths `tree` adds over `HEAD` in `worktree`."
  @spec added(Path.t(), String.t()) :: [String.t()]
  def added(worktree, tree) do
    case Git.run(worktree, [
           "diff",
           "--name-only",
           "--no-renames",
           "--diff-filter=A",
           "HEAD",
           tree
         ]) do
      {:ok, out} -> String.split(out, "\n", trim: true)
      {:error, _} -> []
    end
  end

  @doc "A finding's file, line and message on one line."
  @spec place(map()) :: String.t()
  def place(f) do
    at = Enum.join(Enum.reject([f[:file], f[:line]], &is_nil/1), ":")
    fix = if f[:fix], do: " (fix: #{f[:fix]})", else: ""
    log = if f[:log], do: " (log: #{f[:log]})", else: ""
    if at == "", do: f.message <> fix <> log, else: "#{at} #{f.message}#{fix}#{log}"
  end

  defp finding(message),
    do: %{step: "finish", file: nil, line: nil, message: message, fix: nil, blocking: true}
end
