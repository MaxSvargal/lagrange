defmodule Gatehouse.OpenSpec.TaskFamilies do
  @moduledoc """
  A task plans no hand-written module of a family a declaration replaces
  (`verification/FR-12283`): a finding for each open task that names a module
  matching a pattern of `openspec: [task_families:]`, which no `lib/` defines
  where HEAD left the base, without the marker `{by hand: FAMILY, REASON}`.
  A change of level `process` and a task the base already holds so are not
  judged.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.{Base, Finding}
  alias Gatehouse.OpenSpec.{Metadata, Tasks, Tree}

  @module ~r/\b[A-Z]\w*(?:\.[A-Z]\w*)*/u

  @impl true
  def findings(root) do
    settings = Gatehouse.OpenSpec.settings(root)

    case settings[:task_families] do
      [] -> []
      families -> judge(root, settings, compile(families), Base.ref(root))
    end
  end

  defp judge(root, settings, families, ref) do
    case Base.fork(root, ref) do
      {:ok, fork} -> root |> planned(settings, families, ref) |> unknown(root, fork, settings)
      {:error, reason} -> [%Finding{rule: "task family", advisory: true, message: reason}]
    end
  end

  defp compile(families) do
    for {name, pattern} <- families do
      source = pattern |> Regex.escape() |> String.replace("\\*", ".+")
      {to_string(name), Regex.compile!("\\A#{source}\\z", "u")}
    end
  end

  defp planned(root, settings, families, ref) do
    exit = settings[:task_family_exit]

    for change <- Tree.load(root, settings).changes,
        Metadata.text(change.metadata, "level") != "process",
        [_ | _] = now <- [by_hand(change.tasks, families, exit)],
        held = MapSet.new(held(root, ref, change, families, exit), &key/1),
        plan <- now,
        key(plan) not in held,
        do: {change, plan}
  end

  defp held(root, ref, change, families, exit) do
    case Base.show(root, ref, change.tasks_path) do
      {:ok, body} -> by_hand(body, families, exit)
      :error -> []
    end
  end

  defp key({task, family, module}), do: {task.id, family, module}

  defp by_hand(body, families, exit) do
    for task <- Tasks.parse(body),
        task.box != :ticked,
        [module] <- Enum.uniq(Regex.scan(@module, task.text)),
        {family, pattern} <- families,
        Regex.match?(pattern, module),
        not exit?(task.text, exit, family),
        do: {task, family, module}
  end

  defp exit?(text, word, family) do
    Regex.match?(
      ~r/\{#{Regex.escape(word)}:\s*#{Regex.escape(family)}\s*,\s*[^\s}][^}]*\}/u,
      Regex.replace(~r/`[^`]*`/, text, "")
    )
  end

  defp unknown([], _root, _fork, _settings), do: []

  defp unknown(plans, root, fork, settings) do
    defined = defined(root, fork)

    for {change, {task, family, module}} <- plans,
        not Enum.any?(defined, &(&1 == module or String.ends_with?(&1, "." <> module))),
        do: finding(change, task, family, module, settings[:task_family_exit])
  end

  defp defined(root, fork) do
    args = ["grep", "-hoE", "defmodule +[[:alnum:]_.]+", fork, "--", ":(glob)**/lib/**/*.ex"]
    {out, _none_is_1} = System.cmd("git", args, cd: root, stderr_to_stdout: true)
    for "defmodule" <> name <- String.split(out, "\n"), do: String.trim(name)
  end

  defp finding(change, task, family, module, exit) do
    %Finding{
      rule: "task family",
      file: change.tasks_path,
      line: task.line,
      message:
        "#{change.id}: task #{task.id || "at this line"} plans #{module} by hand, of the family " <>
          "\"#{family}\"; declare it instead, or mark the task `{#{exit}: #{family}, REASON}`"
    }
  end
end
