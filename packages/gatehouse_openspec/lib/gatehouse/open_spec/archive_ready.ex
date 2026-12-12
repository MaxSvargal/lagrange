defmodule Gatehouse.OpenSpec.ArchiveReady do
  @moduledoc """
  Whether one change can be archived, as the reasons it cannot
  (`verification/FR-1073`): an unticked task that is not deferred
  (`verification/FR-9167`) in the file its schema's
  `apply: tracks:` names, a strict validation failure, a MODIFIED, REMOVED
  or RENAMED title the living spec lacks (naming the unarchived change
  that ADDs it, when one does), an ADDED title the living spec already
  holds, an SCR with no `## Decision` or `## Resolution`, a test or support file that loads a path under
  the change's directory (`Gatehouse.OpenSpec.ChangePathRefs`), and a ticked task
  without the notes `tick_requires:` names (`Gatehouse.OpenSpec.TaskLedger`).
  When nothing else holds it, the change is archived with
  `Gatehouse.OpenSpec.Archive` in a throwaway copy of the tree, and a
  scenario-link or obligation-lock finding that copy has and the tree
  lacks is a reason (`verification/FR-1073`). Titles match with backticks
  and case ignored. With `verify: true` the task `archive_ready: [verify:]`
  names runs with the change id.
  """
  @moduledoc tier: :public

  alias Gatehouse.Finding

  alias Gatehouse.OpenSpec.{
    Archive,
    Metadata,
    ObligationLock,
    ScenarioLinks,
    TaskLedger,
    Tasks,
    Tree,
    Validity
  }

  @section ~r/^\#\#\s+(?<verb>ADDED|MODIFIED|REMOVED|RENAMED)\s+Requirements/
  @requirement ~r/^\#\#\#\s+Requirement:\s+(?<title>.+?)\s*$/
  @renamed_to ~r/^-\s+TO:\s+`\#\#\#\s+Requirement:\s+(.+)`\s*$/m

  @doc "The reasons `id` under `root` cannot be archived; `[]` when it can."
  @spec reasons(Path.t(), String.t(), keyword()) :: [String.t()]
  def reasons(root, id, opts \\ []) do
    settings = Gatehouse.OpenSpec.settings(root)
    tree = Tree.load(root, settings)

    case Enum.find(tree.changes, &(&1.id == id)) do
      nil ->
        ["no open change #{id} under #{Tree.changes_dir(settings[:root])}"]

      change ->
        tracked = tracked(root, settings[:root], change)
        body = read(root, Path.join(change.dir, tracked))

        reasons =
          Enum.reject(
            [tasks(tracked, body), validity(root, id, settings[:validate])] ++
              deltas(tree, change) ++
              scrs(root, change) ++
              path_refs(root, id) ++
              Enum.map(
                TaskLedger.unnoted(body || "", settings[:tick_requires], root),
                &"#{tracked}: #{&1}"
              ) ++
              verify(root, id, settings[:archive_ready], Keyword.get(opts, :verify, false)),
            &is_nil/1
          )

        if reasons == [] and change.deltas != [],
          do: after_archive(root, id, settings[:root]),
          else: reasons
    end
  end

  defp after_archive(root, id, openspec_root) do
    dir = Path.join(System.tmp_dir!(), "archive-ready-#{System.unique_integer([:positive])}")
    worktree? = worktree?(root)

    try do
      copy(root, dir, openspec_root, worktree?)

      case Archive.run(dir, id, validate: false) do
        :ok ->
          held = MapSet.new(archive_findings(root), &key/1)

          for finding <- archive_findings(dir),
              not MapSet.member?(held, key(finding)),
              do: "after archive: " <> Finding.describe(finding)

        {:error, output} ->
          ["after archive: " <> output]
      end
    after
      if worktree?, do: git(root, ["worktree", "remove", "--force", dir])
      File.rm_rf(dir)
      if worktree?, do: git(root, ["worktree", "prune"])
    end
  end

  defp archive_findings(root), do: ScenarioLinks.findings(root) ++ ObligationLock.findings(root)

  defp key(%Finding{rule: rule, file: file, message: message}), do: {rule, file, message}

  defp worktree?(root) do
    match?({"\n", 0}, git(root, ["rev-parse", "--show-prefix"])) and
      match?({_, 0}, git(root, ["rev-parse", "--verify", "-q", "HEAD"]))
  end

  defp copy(root, dir, _openspec_root, false), do: File.cp_r!(root, dir)

  defp copy(root, dir, openspec_root, true) do
    {_, 0} = git(root, ["worktree", "add", "-q", "--detach", dir, "HEAD"])

    {listed, 0} =
      git(root, ["ls-files", "-z", "-m", "-o", "--exclude-standard", "--", openspec_root])

    for path <- String.split(listed, <<0>>, trim: true) do
      from = Path.join(root, path)
      to = Path.join(dir, path)

      if File.regular?(from) do
        File.mkdir_p!(Path.dirname(to))
        File.cp!(from, to)
      else
        File.rm(to)
      end
    end
  end

  defp git(root, args), do: System.cmd("git", args, cd: root, stderr_to_stdout: true)

  defp tracked(root, dir, change) do
    name = Metadata.text(change.metadata, "schema") || "spec-driven"

    [
      Path.join([root, dir, "schemas", name, "schema.yaml"]),
      Path.join(Gatehouse.OpenSpec.Schemas.dir(), "#{name}/schema.yaml")
    ]
    |> Enum.find(&File.regular?/1)
    |> case do
      nil ->
        "tasks.md"

      path ->
        case YamlElixir.read_from_file(path) do
          {:ok, %{"apply" => %{"tracks" => tracks}}} when is_binary(tracks) -> tracks
          _ -> "tasks.md"
        end
    end
  end

  defp read(root, path) do
    case File.read(Path.join(root, path)) do
      {:ok, body} -> body
      {:error, _} -> nil
    end
  end

  defp tasks(tracked, nil), do: "no #{tracked}"

  defp tasks(tracked, body) do
    boxes =
      for %{box: box} = t <- Tasks.parse(body), box != :in_progress, do: {box, Tasks.deferred?(t)}

    open = Enum.count(boxes, &(&1 == {:open, false}))

    cond do
      boxes == [] -> "#{tracked} holds no task"
      open > 0 -> "#{open} of #{length(boxes)} tasks in #{tracked} are not ticked"
      true -> nil
    end
  end

  defp validity(root, id, validate) do
    case Validity.change(root, id, validate) do
      :ok -> nil
      {:error, reason} -> "does not validate strictly: #{reason}"
    end
  end

  defp deltas(tree, change) do
    living = Map.new(tree.specs, fn {capability, _path, body} -> {capability, titles(body)} end)

    providers =
      for other <- tree.changes,
          other.id != change.id,
          {capability, _path, body} <- other.deltas,
          {"ADDED", title} <- claims(body),
          reduce: %{} do
        acc -> Map.update(acc, {capability, normalize(title)}, [other.id], &[other.id | &1])
      end

    for {capability, _path, body} <- change.deltas,
        held = MapSet.union(Map.get(living, capability, MapSet.new()), renamed_to(body)),
        {verb, title} <- claims(body),
        reason = delta(verb, title, capability, MapSet.member?(held, normalize(title)), providers),
        do: reason
  end

  defp delta("ADDED", title, capability, true, _),
    do: "ADDED #{inspect(title)} is already in the living #{capability} spec"

  defp delta("ADDED", _, _, false, _), do: nil
  defp delta(_, _, _, true, _), do: nil

  defp delta(verb, title, capability, false, providers) do
    case providers |> Map.get({capability, normalize(title)}, []) |> Enum.sort() do
      [] ->
        "#{verb} #{inspect(title)} is not in the living #{capability} spec"

      by ->
        "#{verb} #{inspect(title)} is added by #{Enum.join(by, ", ")}: archive that change first"
    end
  end

  @doc false
  # Parsed only from `### Requirement:` lines under a delta section, as the
  # OpenSpec CLI reads them: `{verb, title}` in order.
  @spec claims(String.t()) :: [{String.t(), String.t()}]
  def claims(body) do
    body
    |> String.split("\n")
    |> Enum.reduce({[], nil}, fn line, {acc, verb} ->
      cond do
        section = Regex.named_captures(@section, line) -> {acc, section["verb"]}
        is_nil(verb) -> {acc, verb}
        req = Regex.named_captures(@requirement, line) -> {[{verb, req["title"]} | acc], verb}
        true -> {acc, verb}
      end
    end)
    |> elem(0)
    |> Enum.reverse()
  end

  # ⚠️ A MODIFIED block that retitles its requirement carries the new title, which the
  # spec holds once the RENAMED pair beside it applies.
  defp renamed_to(body),
    do: for([_, title] <- Regex.scan(@renamed_to, body), into: MapSet.new(), do: normalize(title))

  defp titles(body) do
    for line <- String.split(body, "\n"),
        %{"title" => title} <- [Regex.named_captures(@requirement, line)],
        into: MapSet.new(),
        do: normalize(title)
  end

  @doc false
  # A title as `openspec archive` matches it: backticks dropped, case ignored.
  @spec normalize(String.t()) :: String.t()
  def normalize(title),
    do: title |> String.replace("`", "") |> String.trim() |> String.downcase()

  defp scrs(root, change) do
    for path <- Path.wildcard(Path.join([root, change.dir, "scr", "*.md"])) |> Enum.sort(),
        not (File.read!(path) =~ ~r/^\#\#\s+(Decision|Resolution)/m),
        do: "SCR #{Path.basename(path)} is undecided"
  end

  defp path_refs(root, id) do
    for %{file: file, line: line, change: ^id} <- Gatehouse.OpenSpec.ChangePathRefs.refs(root),
        do:
          "#{file}:#{line} loads a path under openspec/changes/#{id}/; move that file to test/support"
  end

  defp verify(_root, _id, _settings, false), do: []

  defp verify(root, id, settings, true) do
    case Keyword.get(settings, :verify) do
      nil ->
        [
          "--verify: no grader is set; name its task in `openspec: [archive_ready: [verify: \"<task>\"]]`"
        ]

      task ->
        case System.cmd("mix", [task, id], cd: root, stderr_to_stdout: true) do
          {_, 0} -> []
          {output, status} -> ["mix #{task} #{id} exited #{status}:\n#{String.trim(output)}"]
        end
    end
  end
end
