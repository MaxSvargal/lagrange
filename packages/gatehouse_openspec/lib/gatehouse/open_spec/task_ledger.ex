defmodule Gatehouse.OpenSpec.TaskLedger do
  @moduledoc """
  A change's task list keeps its tasks (`verification/FR-1004`). Each
  `tasks.md` under `<root>/changes/` that the diff against the base
  (`Gatehouse.Base`) touches is read twice: where HEAD left the base, and
  as the working tree holds it. A task is a `- [ ]` or `- [x]` line; its
  key is the number it starts with, else its whole text, and the indented
  lines under it are its notes.

  A finding is a task the base holds and the working tree lost, a task
  whose line changed, or a task the diff ticks without a note starting
  with each line `openspec: [tick_requires: [...]]` names. Notes may grow
  freely. A tick is also a finding while its task holds a `{later:}` or
  waits note, and, in the runner's task gate (`GATEHOUSE_TASK_GATE`), while
  a `Caught-by:` file it cites did not run green there
  (`verification/FR-10453`) or a behaviour task's record says its tests did
  not run; the coder's `--record` check refuses that record too. An accepted SCR may cover a changed text (`Gatehouse.OpenSpec.Scr`),
  as may the last commit on that `tasks.md` when it carries the full person
  trailer set and `Change:` naming the change and holds the text as it is
  (`verification/FR-1423`).
  A change moved under `changes/archive/` is read at its new path. An
  agent's finding blocks; anyone else's is reported (`Gatehouse.Actor`).
  A merge that takes a `tasks.md` as its other parent holds it rewrites
  nothing: that parent committed it. That holds for the merge in progress
  and for each merge between the base and HEAD, while the working tree
  keeps that parent's text. On the base it ends `skipped`. With
  `openspec: [unrecorded_ceiling: FILE]` it also counts the ticked tasks of the tree
  with no fault record against the number in FILE (`verification/FR-12284`).
  """
  @moduledoc tier: :public

  alias Gatehouse.{Actor, Base, Config}
  alias Gatehouse.OpenSpec.{Scr, Tasks, Tier}

  @id ~r/^\d+(?:\.\d+)*(?=\s|$)/
  @note ~r/\A`?(?<path>[^\s:`]+)`?(?::\d+)? -- \S/
  @named 10
  @deferral ~r/\{(?:later|waits?)\s*:|^waits?(?:_on_task|_on_change)?\b/im
  @untested ~r/\bnone of (?:its|the|these) tests\b|\btests?\b[^.\n]{0,40}?\b(?:not|never|n't)\s+(?:been\s+)?(?:run|ran)\b|тест\w*[^.\n]{0,40}?\bне\s+(?:запуска|запущ|прогоня|прогна|выполня)/iu

  @doc "The `task_ledger` gate step over the project root."
  @spec step() :: Gatehouse.Step.t()
  def step do
    %Gatehouse.Step{
      name: "task_ledger",
      checks:
        "an agent's diff keeps each change's tasks and ticks a task with its evidence (`verification/FR-1004`)",
      command: "Gatehouse.OpenSpec.TaskLedger.run/2",
      run: fn _argv -> run(Config.root()) end,
      load: :steady,
      actor: true,
      guards: :security,
      fix:
        {:edit,
         "the tasks.md above: put the task or its text back, or add the line its tick needs; a deliberate rewrite is a person commit with `Approved-By: person`, `Approval-Rule: by-name`, `Person:` and `Change:` naming the change"}
    }
  end

  @doc false
  # The step's outcome over `root`. `actor:`, `base:`, `openspec_root:` and
  # `tick_requires:` default to the environment, the resolved base and the
  # `openspec:` settings.
  @spec run(Path.t(), keyword()) ::
          :ok | {:ok | :error | :warned | :skipped, String.t()}
  def run(root \\ Config.root(), opts \\ []) do
    base = Keyword.get_lazy(opts, :base, fn -> Base.ref(root) end)

    with nil <- Base.skip(root, base),
         {:ok, changes} <- Base.changes(root, base) do
      setting = fn key -> Keyword.get_lazy(opts, key, fn -> setting(root, key) end) end
      actor = Keyword.get_lazy(opts, :actor, &Actor.current/0)
      prefix = Path.split(setting.(:openspec_root)) ++ ["changes"]
      sanctioned = Scr.sanctioned(root, base, Path.join(prefix), actor)

      {findings, accepted} =
        findings(
          root,
          base,
          changes,
          prefix,
          {setting.(:tick_requires), sanctioned, gate_result(opts)}
        )

      findings = findings ++ unrecorded(root, changes, setting)
      "task_ledger" |> Actor.outcome(findings, actor) |> accepted(accepted)
    else
      reason when is_binary(reason) -> {:skipped, reason}
      {:error, message} -> {:error, message}
    end
  end

  # `verification/FR-1423`: the pass line names each person commit whose
  # rewrite it accepted, once.
  defp accepted(:ok, [_ | _] = accepted) do
    named = Enum.map_join(accepted, ", ", fn {sha, name} -> "person commit #{sha} (#{name})" end)
    line = "task_ledger: passed; a task text rewritten by #{named}"
    Mix.shell().info(line)
    {:ok, line}
  end

  defp accepted(outcome, _accepted), do: outcome

  defp unrecorded(root, changes, setting) do
    if file = setting.(:unrecorded_ceiling) do
      touched = MapSet.new(changes, &elem(&1, 1))

      found =
        for path <- task_files(root, setting.(:openspec_root)),
            task <- parse(File.read!(Path.join(root, path))),
            task.ticked? and not recorded?(task),
            do: {path not in touched, path, label(task)}

      over(file, found, limit(Path.join(root, file)))
    else
      []
    end
  end

  defp recorded?(task) do
    Enum.any?(task.notes, &String.starts_with?(&1, "Fault-injection:")) or
      Enum.any?([task.text | task.notes], &(Tier.no_behavior(&1) not in [nil, ""]))
  end

  defp limit(path) do
    with {:ok, text} <- File.read(path), {:ok, limit} <- Gatehouse.Ceilings.parse(text) do
      limit
    else
      _ -> 0
    end
  end

  defp over(_file, found, limit) when length(found) <= limit, do: []

  defp over(file, found, limit) do
    named =
      found
      |> Enum.sort()
      |> Enum.take(@named)
      |> Enum.map_join(", ", fn {_untouched, path, label} -> "#{path} task #{label}" end)

    [
      "#{length(found)} ticked tasks have no fault record, above the ceiling #{limit} in #{file}, " <>
        "those this diff touches first: #{named}; add the `Fault-injection:` line or the no-behavior marker"
    ]
  end

  defp setting(root, :openspec_root), do: Gatehouse.OpenSpec.settings(root)[:root]
  defp setting(root, key), do: Gatehouse.OpenSpec.settings(root)[key]

  defp findings(root, base, changes, prefix, rules) do
    placed =
      for {kind, path} <- changes,
          place = place(path, prefix),
          place != nil,
          do: {kind, path, place}

    archived = for {:added, path, {:archived, dir}} <- placed, do: {dir, path}

    judged =
      for {kind, path, {:live, name}} <- placed,
          do: judge(root, base, {kind, path, name}, archived, rules)

    {Enum.flat_map(judged, &elem(&1, 0)), judged |> Enum.flat_map(&elem(&1, 1)) |> Enum.uniq()}
  end

  defp place(path, prefix) do
    case Enum.split(Path.split(path), length(prefix)) do
      {^prefix, ["archive", dir, "tasks.md"]} -> {:archived, dir}
      {^prefix, [name, "tasks.md"]} -> {:live, name}
      _other -> nil
    end
  end

  defp judge(root, base, {kind, path, name}, archived, rules) do
    held =
      case Base.show(root, base, path) do
        {:ok, text} -> parse(text)
        :error -> []
      end

    text = current(root, kind, path, name, archived)

    if merged_as_is?(root, base, kind, path, text),
      do: {[], []},
      else: judged(root, base, {path, name}, held, parse(text), rules)
  end

  defp judged(root, base, {path, name}, held, now, {requires, sanctioned, passed}) do
    found = Map.new(now, &{&1.key, &1})
    ticked = MapSet.new(for task <- held, task.ticked?, do: task.key)

    rewritten =
      for task <- held,
          not rewrite_sanctioned?(task, Map.get(found, task.key), path, sanctioned),
          do: {task, Map.get(found, task.key)}

    person =
      if Enum.any?(rewritten, fn {task, held_now} ->
           held_now != nil and held_now.text != task.text
         end),
         do: person_rewrite(root, base, path, name)

    {by_person, judged} = Enum.split_with(rewritten, &person_sanctioned?(&1, person))

    kept =
      for {task, held_now} <- judged,
          message <- kept(task, held_now, name, base),
          do: "#{path}: #{message}"

    evidenced =
      for task <- now,
          task.ticked?,
          not MapSet.member?(ticked, task.key),
          message <-
            missing(task, requires, root) ++ deferred(task) ++ untested(task, passed),
          do: "#{path}: #{message}"

    unproven =
      for {task, cited} <- if(passed, do: to_prove(root, path), else: []),
          cited not in passed,
          do:
            "#{path}: task #{label(task)} cites `Caught-by: #{cited}`, which the task gate did not run green"

    accepted = if by_person == [], do: [], else: [{elem(person, 0), name}]
    {kept ++ evidenced ++ unproven, accepted}
  end

  # `verification/FR-1423`: the last one-parent commit on `path` since the
  # base, when it carries the full person trailer set and `Change: name`,
  # with each task's text as that commit holds it.
  defp person_rewrite(root, base, path, name) do
    with {sha, fields} <- Base.last_commit_trailers(root, base, path),
         person when person != nil <- Base.person_trailers(fields),
         ^name <- fields["change"],
         {text, 0} <-
           System.cmd("git", ["show", "#{sha}:./#{path}"], cd: root, stderr_to_stdout: true) do
      {sha, Map.new(parse(text), &{&1.key, &1.text})}
    else
      _ -> nil
    end
  end

  # ⚠️ Only a changed text: a lost task stays a finding whatever commit made it.
  defp person_sanctioned?({_task, nil}, _person), do: false
  defp person_sanctioned?(_rewrite, nil), do: false

  defp person_sanctioned?({task, now}, {_sha, texts}),
    do: now.text != task.text and Map.get(texts, task.key) == now.text

  @doc """
  The ticked tasks of a `tasks.md` `body` that lack a note starting with
  each line of `requires`, or whose note does not read
  `<path>[:<line>] -- <what>` with a path under `root`, one message each.
  A task line holding `{no-behavior: <reason>}` needs no note
  (`verification/FR-1074`).
  """
  @spec unnoted(String.t(), [String.t()], Path.t()) :: [String.t()]
  def unnoted(body, requires, root) when is_binary(body),
    do:
      for(
        task <- parse(body),
        task.ticked?,
        message <- missing(task, requires, root),
        do: message
      )

  @doc """
  What `unnoted/3` reports on task `id` of a `tasks.md` `body` once it is
  ticked, ticked or not now: the check a coder runs before the runner's tick.
  """
  @spec unnoted_once_ticked(String.t(), String.t(), [String.t()], Path.t()) :: [String.t()]
  def unnoted_once_ticked(body, id, requires, root) when is_binary(body),
    do:
      for(
        task <- parse(body),
        task.key == id,
        message <- missing(task, requires, root) ++ untested(task, []),
        do: message
      )

  @doc """
  The test files the runner's task gate ran green, from the JSON file
  `opts[:gate_result]` or `GATEHOUSE_TASK_GATE` names (`{"passed": [PATH]}`,
  `verification/FR-10453`); `nil` outside a task gate, `[]` for a file that
  cannot be read.
  """
  @spec gate_result(keyword()) :: [String.t()] | nil
  def gate_result(opts \\ []) do
    with path when is_binary(path) and path != "" <-
           Keyword.get_lazy(opts, :gate_result, fn ->
             Gatehouse.Config.env("GATEHOUSE_TASK_GATE")
           end) do
      with {:ok, body} <- File.read(path),
           {:ok, %{"passed" => passed}} when is_list(passed) <- JSON.decode(body) do
        passed
      else
        _ -> []
      end
    else
      _ -> nil
    end
  end

  @doc "The `Caught-by:` paths of a parsed task's notes."
  @spec caught_by(map()) :: [String.t()]
  def caught_by(task) do
    for "Caught-by:" <> rest <- task.notes,
        %{"path" => path} <- [Regex.named_captures(@note, String.trim(rest))],
        uniq: true,
        do: path
  end

  @doc """
  What the task gate of the working tree at `root` proves of the `tasks.md` at
  `path` (`verification/FR-10453`): `{task, cited}` for each `Caught-by:` path
  of a behaviour task ticked there and open at HEAD.
  """
  @spec to_prove(Path.t(), String.t()) :: [{map(), String.t()}]
  def to_prove(root, path) do
    held =
      case System.cmd("git", ["show", "HEAD:./#{path}"], cd: root, stderr_to_stdout: true) do
        {body, 0} -> for task <- parse(body), task.ticked?, into: MapSet.new(), do: task.key
        _ -> MapSet.new()
      end

    with {:ok, body} <- File.read(Path.join(root, path)) do
      for task <- parse(body),
          task.ticked? and not MapSet.member?(held, task.key),
          Tier.no_behavior(task.text) in [nil, ""],
          cited <- caught_by(task),
          do: {task, cited}
    else
      _ -> []
    end
  end

  # verification/FR-10453: a tick holding a deferral or a wait is a tick with a known gap;
  # a marker inside backticks is text (verification/FR-9144).
  defp deferred(task) do
    text = Enum.map_join([task.text | task.notes], "\n", &String.replace(&1, ~r/`[^`]*`/, ""))

    if Regex.match?(@deferral, text),
      do: [
        "task #{label(task)} is ticked while it holds a `{later:}` or waits note; finish what it defers, or leave it open"
      ],
      else: []
  end

  defp missing(_task, [], _root), do: []

  defp missing(task, requires, root) do
    cond do
      Tier.no_behavior(task.text) not in [nil, ""] ->
        []

      Tier.no_behavior_opened?(task.text) ->
        [
          "task #{label(task)} has a `{no-behavior:}` marker with no reason, or one that does not close on its line"
        ]

      true ->
        for line <- requires, message <- note_for(task, line, root), do: message
    end
  end

  defp untested(_task, nil), do: []

  defp untested(task, _passed) do
    if Tier.no_behavior(task.text) in [nil, ""] and
         Enum.any?(task.notes, &Regex.match?(@untested, &1)),
       do: [
         "task #{label(task)} is ticked while its record says its tests did not run; run them with `mix lagrange.focus FILE` (it reaches a seat when this host has no database) and record the run, or leave the task open"
       ],
       else: []
  end

  defp note_for(task, line, root) do
    case for(note <- task.notes, String.starts_with?(note, line), do: note) do
      [] ->
        ["task #{label(task)} is ticked without a `#{line}` line"]

      notes ->
        if Enum.any?(notes, &shaped?(String.replace_prefix(&1, line, ""), root)),
          do: [],
          else: [
            "task #{label(task)} has a `#{line}` note that does not read `<path>[:<line>] -- <what>` with a path in the working tree: #{inspect(hd(notes))}"
          ]
    end
  end

  defp shaped?(rest, root) do
    case Regex.named_captures(@note, String.trim(rest)) do
      %{"path" => path} -> File.exists?(Path.join(root, path))
      nil -> false
    end
  end

  defp merged_as_is?(root, base, kind, path, text) do
    Enum.any?(merge_heads(root, base), fn head ->
      case System.cmd("git", ["show", "#{head}:./#{path}"], cd: root, stderr_to_stdout: true) do
        {held, 0} -> held == text
        _missing -> kind == :deleted and text == ""
      end
    end)
  end

  defp merge_heads(root, base) do
    pending =
      case System.cmd("git", ["rev-parse", "-q", "--verify", "MERGE_HEAD"],
             cd: root,
             stderr_to_stdout: true
           ) do
        {sha, 0} -> [String.trim(sha)]
        _none -> []
      end

    committed =
      case System.cmd("git", ["log", "--merges", "--format=%P", "#{base}..HEAD"],
             cd: root,
             stderr_to_stdout: true
           ) do
        {out, 0} -> out |> String.split("\n", trim: true) |> Enum.flat_map(&tl(String.split(&1)))
        _none -> []
      end

    pending ++ committed
  end

  defp current(root, :deleted, _path, name, archived) do
    case Enum.find(archived, fn {dir, _path} -> String.ends_with?(dir, "-" <> name) end) do
      {_dir, moved} -> File.read!(Path.join(root, moved))
      nil -> ""
    end
  end

  defp current(root, _kind, path, _name, _archived), do: File.read!(Path.join(root, path))

  # ⚠️ Only a changed text: a lost task stays a finding whatever covers it.
  defp rewrite_sanctioned?(_task, nil, _path, _sanctioned), do: false

  defp rewrite_sanctioned?(task, _now, path, sanctioned),
    do: MapSet.member?(sanctioned, "#{path}##{task.key}")

  defp kept(task, nil, name, base),
    do: ["change #{name} lost task #{label(task)} since #{base}"]

  defp kept(%{text: text}, %{text: text}, _name, _base), do: []

  defp kept(task, now, name, base),
    do: [
      "change #{name} changed the text of task #{label(task)} since #{base}: #{inspect(task.text)} is now #{inspect(now.text)}"
    ]

  defp label(%{key: key, text: key}), do: inspect(key)
  defp label(%{key: key}), do: key

  defp parse(body) do
    body
    |> String.split("\n")
    |> Enum.reduce({[], false}, fn line, {tasks, open?} ->
      case Tasks.line(line) do
        %{box: box} = task when box != :in_progress ->
          text = after_box(task)
          {[%{key: key(text), text: text, ticked?: box == :ticked, notes: []} | tasks], true}

        _none_or_in_progress ->
          note(line, tasks, open?)
      end
    end)
    |> elem(0)
    |> Enum.reverse()
  end

  defp after_box(%{lead: lead, text: text}) do
    <<"- [", _box, "]", rest::binary>> = String.trim_leading(lead)
    String.trim(rest <> text)
  end

  defp note(line, [task | rest] = tasks, true) do
    cond do
      String.match?(line, ~r/^\s+\S/) ->
        {[%{task | notes: [String.trim(line) | task.notes]} | rest], true}

      String.trim(line) == "" ->
        {tasks, true}

      true ->
        {tasks, false}
    end
  end

  defp note(_line, tasks, _open?), do: {tasks, false}

  @doc """
  The tasks of a `tasks.md` `body` in order, as this ledger reads them:
  each with its `key` (the number it starts with, else its whole text),
  `text`, `ticked?` and the indented `notes` under it, top first.
  """
  @spec tasks(String.t()) :: [
          %{key: String.t(), text: String.t(), ticked?: boolean(), notes: [String.t()]}
        ]
  def tasks(body) when is_binary(body),
    do: body |> parse() |> Enum.map(&%{&1 | notes: Enum.reverse(&1.notes)})

  @doc """
  The dead task records of every `tasks.md` under `<openspec_root>/changes/`,
  archive included (`verification/FR-1398`): each note of a ticked task that
  starts with a line of `tick_requires` and names a path that does not exist
  under `root`, as `{tasks_md, line, label, path}`. A path under
  `<openspec_root>/changes/<id>/` is also looked up under
  `changes/archive/*-<id>/`; a path the `removed` list holds passes. Options
  `openspec_root:`, `tick_requires:` and `removed_files:` default to the
  `openspec:` settings.
  """
  @spec records(Path.t(), keyword()) :: [{String.t(), pos_integer(), String.t(), String.t()}]
  def records(root \\ Config.root(), opts \\ []) do
    setting = fn key -> Keyword.get_lazy(opts, key, fn -> setting(root, key) end) end
    openspec = setting.(:openspec_root)
    requires = setting.(:tick_requires) || []
    removed = removed(root, setting.(:removed_files))

    for rel <- task_files(root, openspec),
        {line, label, path} <- noted_paths(File.read!(Path.join(root, rel)), requires),
        path not in removed,
        not present?(root, openspec, path),
        do: {rel, line, label, path}
  end

  # Every `tasks.md` under `<openspec>/changes/`, archive included, relative to `root`.
  defp task_files(root, openspec) do
    for listed <-
          Gatehouse.SourceRules.listed(Path.join(root, openspec), "changes/**/tasks.md",
            excluded: true
          ),
        do: Path.join(openspec, listed)
  end

  defp removed(_root, nil), do: MapSet.new()

  defp removed(root, file) do
    case File.read(Path.join(root, file)) do
      {:ok, text} ->
        for line <- String.split(text, "\n"),
            path = line |> String.split("\t") |> hd() |> String.trim(),
            path != "",
            into: MapSet.new(),
            do: path

      {:error, _} ->
        MapSet.new()
    end
  end

  defp present?(root, openspec, path) do
    prefix = openspec <> "/changes/"

    File.exists?(Path.join(root, path)) or
      (String.starts_with?(path, prefix) and
         archived?(root, openspec, Path.split(String.replace_prefix(path, prefix, ""))))
  end

  defp archived?(root, openspec, [id | rest]) when id != "archive" and rest != [],
    do: Path.wildcard(Path.join([root, openspec, "changes", "archive", "*-" <> id | rest])) != []

  defp archived?(_root, _openspec, _parts), do: false

  # Each `{line, label, path}` a ticked task's note names, the note starting
  # with one of `requires`; a note that does not read `<path> -- <what>` names none.
  defp noted_paths(body, requires) do
    body
    |> String.split("\n")
    |> Enum.with_index(1)
    |> Enum.reduce({[], nil}, fn {line, number}, {found, ticked?} ->
      cond do
        task = Tasks.line(line) ->
          {found, task.box == :ticked}

        ticked? == nil ->
          {found, nil}

        String.match?(line, ~r/^\s+\S/) ->
          note = String.trim(line)

          paths =
            for required <- requires,
                ticked?,
                String.starts_with?(note, required),
                rest = String.trim(String.replace_prefix(note, required, "")),
                %{"path" => path} <- [Regex.named_captures(@note, rest)],
                do: {number, String.trim_trailing(required, ":"), path}

          {found ++ paths, ticked?}

        String.trim(line) == "" ->
          {found, ticked?}

        true ->
          {found, nil}
      end
    end)
    |> elem(0)
  end

  defp key(text) do
    case Regex.run(@id, text) do
      [id] -> id
      nil -> text
    end
  end
end
