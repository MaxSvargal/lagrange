defmodule Gatehouse.OpenSpec.Ready do
  @moduledoc """
  Reads a change's open tasks against a tree before any turn is spent on
  them (`verification/FR-1178`): a `mix` task named in a task's Verify text
  that the tree does not define, a task that waits for a change still under
  `openspec/changes/` with an open task (or no task), a `depends_on` change
  not met (`verification/FR-1293`), a task with no `{tokens: N}`
  estimate, and a task with no tier or a marker key twice.

  A finding is `%{change:, task:, kind:, level:, message:}`, `kind` one of
  `:mix_task`, `:waits`, `:depends`, `:estimate`, `:tier` (no `{tier:}`
  marker, `verification/FR-9144`), `:marker` (one key marked twice), `:scr` (an open SCR names the task, `verification/FR-9148`),
  `:scr_unread` (an open SCR that names no task), `:thin` (no file path or no
  scenario id, `verification/FR-9146`), and `level` `:error` when
  the task cannot run on the tree or `:warning`. Nothing is compiled and
  nothing leaves the machine; in a tree git does not read, no Mix task is
  reported.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.{DependencyMet, Roadmap, Scr, Tasks, Tier}

  @type finding :: %{
          change: String.t(),
          task: String.t() | nil,
          kind:
            :mix_task
            | :waits
            | :depends
            | :estimate
            | :tier
            | :marker
            | :scr
            | :scr_unread
            | :thin,
          level: :error | :warning,
          message: String.t()
        }

  @lands ~r/\b(?:after|once|when|until)\s+`([a-z0-9][a-z0-9-]*)`\s+(?:has\s+|have\s+)?(?:lands?|landed)\b/i
  @verify ~r/\bVerify\b(.*?)(?=Fault-injection plan|\z)/s
  @mix ~r/(?:^|[\s&;|(])mix\s+([a-z][A-Za-z0-9_.]*)/

  @doc "Every finding for `change` under `root`, its tasks first."
  @spec change(Path.t(), String.t()) :: [finding()]
  def change(root, change) do
    body =
      case File.read(Path.join([root, "openspec", "changes", change, "tasks.md"])) do
        {:ok, body} -> body
        {:error, _} -> nil
      end

    tasks(root, change, Tasks.parse(body)) ++ depends(root, change)
  end

  @doc """
  The findings for the open numbered tasks among `tasks`, parsed from
  `change`'s `tasks.md`. `:defined` is the Mix tasks `root` defines, as
  `defined/1` read them; without it the tree is read.
  """
  @spec tasks(Path.t(), String.t(), [map()], keyword()) :: [finding()]
  def tasks(root, change, tasks, opts \\ []) do
    open = Enum.filter(tasks, &(&1.box == :open and is_binary(&1.id)))
    defined = Keyword.get_lazy(opts, :defined, fn -> defined(root) end)
    outside = Enum.map_join(tasks, "\n", &without_verify(&1.text))
    scrs = scrs(root, change, tasks, opts[:settings] || Gatehouse.OpenSpec.settings(root))

    Enum.flat_map(open, fn task ->
      waits(root, change, task) ++
        mix_tasks(change, task, defined, outside) ++
        estimate(change, task) ++
        thin(change, task) ++
        tier(change, task) ++ duplicates(change, task) ++ scr_errors(change, task, scrs)
    end) ++ scr_unread(change, scrs)
  end

  @doc "A finding as one line."
  @spec describe(finding()) :: String.t()
  def describe(%{task: nil} = f), do: "#{f.change}: #{f.level}: #{f.message}"
  def describe(f), do: "#{f.change} #{f.task}: #{f.level}: #{f.message}"

  defp waits(root, change, task) do
    for [_, name] <- Regex.scan(@lands, task.text),
        File.dir?(Path.join([root, "openspec", "changes", name])),
        not finished?(root, name),
        do:
          finding(
            change,
            task,
            :waits,
            :error,
            "waits for #{name} to land, and it has an open task"
          )
  end

  defp mix_tasks(_change, _task, :unknown, _outside), do: []

  defp mix_tasks(change, task, defined, outside) do
    for name <- verify_tasks(task.text),
        not MapSet.member?(defined, name),
        not builtin?(name),
        not String.contains?(outside, name) do
      finding(
        change,
        task,
        :mix_task,
        :error,
        "Verify names `mix #{name}`, which the base does not define"
      )
    end
    |> Enum.uniq()
  end

  defp estimate(change, task) do
    if Map.has_key?(task.markers, "tokens"),
      do: [],
      else: [finding(change, task, :estimate, :warning, "has no {tokens: N} estimate")]
  end

  @doc """
  What makes `task`, a parsed open task, thin (`verification/FR-9146`):
  `"file path"` and `"scenario id"` when its text, indented lines included,
  names none; `[]` for a task that is not thin, a `{no-behavior:}` task or one
  tiered `gate` or `mechanical`. The brief turn of `coding-loop/FR-2164` takes
  exactly the tasks this names.
  """
  @spec thin(map()) :: [String.t()]
  def thin(task) do
    if Tier.no_behavior(task.text) || task.markers["tier"] in ["gate", "mechanical"] do
      []
    else
      [Tasks.paths(task.text) == [] && "file path", !Tier.scenario?(task.text) && "scenario id"]
      |> Enum.filter(& &1)
    end
  end

  # A task a Sonnet turn cannot start from: no file path or no scenario id
  # (`verification/FR-9146`). A warning only.
  defp thin(change, task) do
    case thin(task) do
      [] ->
        []

      missing ->
        [
          finding(
            change,
            task,
            :thin,
            :warning,
            "is thin: it names no #{Enum.join(missing, " and no ")}"
          )
        ]
    end
  end

  defp tier(change, task) do
    if Map.has_key?(task.markers, "tier"),
      do: [],
      else: [finding(change, task, :tier, :warning, "has no {tier: NAME} marker")]
  end

  defp duplicates(change, task) do
    for key <- Tasks.duplicates(task.text),
        do: finding(change, task, :marker, :warning, "carries more than one {#{key}:} marker")
  end

  # Each SCR file of the change that is open: its task ids and whether it names any.
  defp scrs(root, change, tasks, settings) do
    headers = List.wrap(Keyword.get(settings[:scr] || [], :task_headers, []))
    statuses = settings[:scr_statuses] || %{}
    ids = for t <- tasks, is_binary(t.id), do: t.id
    dir = Path.join([root, "openspec", "changes", change, "scr"])

    for name <- Enum.sort(ls(dir)),
        String.ends_with?(name, ".md"),
        {:ok, text} <- [File.read(Path.join(dir, name))],
        Scr.open?(text, statuses),
        do: {"scr/" <> name, Scr.tasks(text, headers, ids), named?(text, headers)}
  end

  defp named?(text, headers) do
    Regex.match?(~r/^Tasks:/m, text) or Scr.covers(text) != [] or
      Enum.any?(headers, &Regex.match?(~r/^#{Regex.escape(&1)}/m, text))
  end

  defp scr_errors(change, task, scrs) do
    for {file, ids, _named} <- scrs,
        task.id in ids,
        do: finding(change, task, :scr, :error, "an open SCR names it: #{file}")
  end

  defp scr_unread(change, scrs) do
    for {file, [], false} <- scrs,
        do: %{
          change: change,
          task: nil,
          kind: :scr_unread,
          level: :warning,
          message: "#{file} names no task by `Covers: tasks.md#N` or a `Tasks:` line"
        }
  end

  defp depends(root, change) do
    case Enum.find(Roadmap.build(root).changes, &(&1.id == change)) do
      nil ->
        []

      row ->
        for dep <- row.unmet_dependencies,
            do: %{
              change: change,
              task: nil,
              kind: :depends,
              level: :error,
              message: "depends on #{dep}, which " <> landed(row.waiting_reasons[dep])
            }
    end
  end

  @doc """
  The open tasks of `change` under `root` that an unmet dependency holds
  (`verification/FR-9123`), each with its holding dependencies and why
  each is unmet. `roadmap` is `root`'s, built when nil.
  """
  @spec held(Path.t(), String.t(), Roadmap.t() | nil) :: %{
          String.t() => [{String.t(), String.t()}]
        }
  def held(root, change, roadmap \\ nil) do
    case Enum.find((roadmap || Roadmap.build(root)).changes, &(&1.id == change)) do
      nil ->
        %{}

      row ->
        Map.new(row.held, fn {task, deps} ->
          {task, for(d <- deps, do: {d, row.waiting_reasons[d]})}
        end)
    end
  end

  defp landed("has not landed"), do: "has not landed"
  defp landed(reason), do: "has not landed: " <> reason

  defp finished?(root, name) do
    case File.read(Path.join([root, "openspec", "changes", name, "tasks.md"])) do
      {:ok, body} -> body |> Tasks.parse() |> DependencyMet.finished?()
      {:error, _} -> false
    end
  end

  defp finding(change, task, kind, level, message),
    do: %{change: change, task: task.id, kind: kind, level: level, message: message}

  defp verify_tasks(text) do
    for [_, part] <- Regex.scan(@verify, text),
        [_, span] <- Regex.scan(~r/`([^`]+)`/, part),
        [_, name] <- Regex.scan(@mix, span),
        do: name
  end

  defp without_verify(text), do: Regex.replace(@verify, text, "")

  defp builtin?(name) do
    Code.ensure_loaded?(Mix.Task) and
      case Mix.Task.get(name) do
        nil -> false
        module -> Application.get_application(module) == :mix
      end
  end

  @doc "The Mix tasks `root` defines, or `:unknown` in a tree git does not read."
  @spec defined(Path.t()) :: MapSet.t(String.t()) | :unknown
  def defined(root) do
    with {:ok, modules} <- git_grep(root, "*.ex", "defmodule Mix\\.Tasks\\.[A-Za-z0-9.]+"),
         {:ok, keys} <-
           git_grep(root, "*mix.exs", "(^|[[:space:][(,])\"?[a-z][A-Za-z0-9_.]*\"?:") do
      declared =
        for line <- modules,
            do:
              line
              |> String.replace_prefix("defmodule Mix.Tasks.", "")
              |> String.split(".")
              |> Enum.map_join(".", &Macro.underscore/1)

      aliases =
        for line <- keys,
            [_, name] <- [Regex.run(~r/"?([a-z][A-Za-z0-9_.]*)"?:$/, line)],
            do: name

      MapSet.new(declared ++ aliases ++ deps(root))
    else
      :error -> :unknown
    end
  end

  defp deps(root) do
    dir = Path.join(root, "deps")

    for dep <- ls(dir),
        file <- ls(Path.join([dir, dep, "lib", "mix", "tasks"])),
        String.ends_with?(file, ".ex"),
        do: Path.basename(file, ".ex")
  end

  defp ls(dir) do
    case File.ls(dir) do
      {:ok, names} -> names
      {:error, _} -> []
    end
  end

  defp git_grep(root, file, pattern) do
    with true <- File.dir?(root),
         {out, status} <-
           System.cmd(
             Gatehouse.Config.override(:git) || "git",
             ["grep", "--untracked", "-h", "-o", "-E", pattern, "--", file],
             cd: root,
             stderr_to_stdout: true
           ) do
      case status do
        0 -> {:ok, String.split(out, "\n", trim: true)}
        1 -> {:ok, []}
        _ -> :error
      end
    else
      _ -> :error
    end
  end
end
