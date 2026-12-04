defmodule Gatehouse.OpenSpec.PersonFiles do
  @moduledoc """
  A person-only action of a change is one file under `person/`, a patch or
  a Markdown action, whose leading lines are its manifest, and a task that
  waits on it carries `{person: person/<file>}` (`verification/FR-1118`).
  Reports a patch outside `person/`, a manifest missing a line, a marker
  naming no file and a legacy marker in an open change.
  """
  @moduledoc tier: :internal

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.{Tasks, Tree}

  @radii ~w(contained coupled critical)
  @marker ~r/\{person:\s*`?([^}`]*?)`?\s*\}/
  @legacy ~r/^(\(attended|Attended\b)|\{operator:/
  @done ~r/^Done:\s*\d{4}-\d{2}-\d{2}\s+\S/m

  @type task :: %{
          number: String.t(),
          ticked?: boolean(),
          text: String.t(),
          notes: [String.t()],
          heading: String.t() | nil
        }

  @impl true
  def blocking?, do: false

  @impl true
  def findings(root) do
    Gatehouse.SourceCache.memoized(fn _memo ->
      tree = Tree.load(root)
      held = held(root, tree)

      for change <- tree.changes,
          files = Map.get(held, change.dir, []),
          finding <-
            strays(change, files) ++ manifests(root, change, files) ++ markers(root, change),
          do: finding
    end)
  end

  # The files under each change folder, from one listing of the checkout
  # shared with the other checks of the run (`gates/FR-028`).
  defp held(root, tree) do
    dirs = MapSet.new(tree.changes, & &1.dir)

    root
    |> Gatehouse.SourceRules.listed(Tree.changes_dir(tree.dir) <> "/**")
    |> Enum.group_by(&owner(&1, dirs))
  end

  defp owner(path, dirs) do
    path
    |> Path.dirname()
    |> Stream.iterate(&Path.dirname/1)
    |> Enum.find(&(MapSet.member?(dirs, &1) or &1 in [".", "/"]))
  end

  defp strays(change, files) do
    for path <- files,
        Path.extname(path) in [".patch", ".diff"],
        not String.starts_with?(path, Path.join(change.dir, "person/")) do
      %Finding{
        rule: "person files",
        file: path,
        message:
          "a person file outside person/: move it to person/ (`mix gatehouse.needs_person --migrate --write`)"
      }
    end
  end

  defp manifests(root, change, files) do
    for path <- files,
        Path.dirname(path) == Path.join(change.dir, "person"),
        not String.starts_with?(Path.basename(path), "."),
        problem <- problems(path, File.read!(Path.join(root, path))) do
      %Finding{rule: "person files", file: path, message: problem}
    end
  end

  defp problems(path, text) do
    case kind(path) do
      nil ->
        ["a person file is a .patch, .diff or .md: rename it or move it out of person/"]

      kind ->
        fields = manifest(text, kind)

        required =
          ["Recommended", "Blast-radius"] ++ if(kind == :action, do: ["Command"], else: [])

        missing =
          for key <- required, blank?(fields[key]), do: "`#{key}:`"

        radius = fields["Blast-radius"]

        Enum.reject(
          [
            missing != [] &&
              "its manifest, the lines before the first blank line, lacks #{Enum.join(missing, ", ")}: add them",
            (not blank?(radius) and radius not in @radii) &&
              "`Blast-radius: #{radius}` is not contained, coupled or critical: use one of them"
          ],
          &(&1 == false)
        )
    end
  end

  defp markers(root, change) do
    for task <- tasks(change.tasks || ""),
        message <- marker_problems(root, change, task) do
      %Finding{
        rule: "person files",
        file: change.tasks_path,
        message: "task #{task.number}: #{message}"
      }
    end
  end

  defp marker_problems(root, change, task) do
    legacy? =
      Regex.match?(@legacy, task.text) or
        Enum.any?(task.notes, &String.starts_with?(&1, "Needs-person:")) or
        (task.heading != nil and task.heading =~ ~r/\(attended\)/i)

    unnamed =
      for name <- marked(task),
          not (String.starts_with?(name, "person/") and
                 File.regular?(Path.join([root, change.dir, name]))),
          do: "`{person: #{name}}` names no file under person/: write the file and name it"

    if(legacy?,
      do: [
        "a legacy person marker: mark it {person: person/<file>} (`mix gatehouse.needs_person --migrate --write`)"
      ],
      else: []
    ) ++ unnamed
  end

  @doc "The files under `person/` of the change folder `dir`, relative to `root`, in path order."
  @spec files(Path.t(), String.t()) :: [String.t()]
  def files(root, dir), do: wildcard(root, Path.join(dir, "person/*"))

  @doc "`:patch` for a `.patch` or `.diff`, `:action` for a `.md`, else `nil`."
  @spec kind(String.t()) :: :patch | :action | nil
  def kind(path) do
    case Path.extname(path) do
      ext when ext in [".patch", ".diff"] -> :patch
      ".md" -> :action
      _ -> nil
    end
  end

  @doc """
  The `Key: value` lines of a person file's manifest: the lines before its
  first blank line, and for a patch also before its first `diff --git` or
  `---` line.
  """
  @spec manifest(String.t(), :patch | :action) :: %{String.t() => String.t()}
  def manifest(text, kind) do
    text
    |> String.split("\n")
    |> Enum.take_while(fn line ->
      String.trim(line) != "" and
        not (kind == :patch and String.starts_with?(line, ["diff --git", "---"]))
    end)
    |> Enum.flat_map(fn line ->
      case Regex.run(~r/^([A-Z][A-Za-z-]*):\s*(.*)$/, line) do
        [_, key, value] -> [{key, String.trim(value)}]
        nil -> []
      end
    end)
    |> Enum.reduce(%{}, fn {key, value}, acc -> Map.put_new(acc, key, value) end)
  end

  @doc "Whether a Markdown action holds its `Done: <YYYY-MM-DD> <who>` line."
  @spec done?(String.t()) :: boolean()
  def done?(text), do: Regex.match?(@done, text)

  @doc "The `{person: <file>}` names a task carries, on its line or the lines under it."
  @spec marked(task()) :: [String.t()]
  def marked(task) do
    for [_, name] <- Regex.scan(@marker, Enum.join([task.text | task.notes], "\n")),
        do: String.trim(name)
  end

  @doc """
  Every numbered task of a `tasks.md` body, ticked or not, with the trimmed
  lines indented under it and the heading it sits under.
  """
  @spec tasks(String.t()) :: [task()]
  def tasks(body) do
    {tasks, _heading} =
      body
      |> String.split("\n")
      |> Enum.reduce({[], nil}, fn raw, {acc, heading} ->
        case {task_line(raw), acc} do
          {%{id: number, box: box, text: text}, _} ->
            task = %{
              number: number,
              ticked?: box == :ticked,
              text: text,
              notes: [],
              heading: heading
            }

            {[task | acc], heading}

          {nil, [task | rest]} when binary_part(raw, 0, min(byte_size(raw), 2)) == "  " ->
            {[%{task | notes: [String.trim(raw) | task.notes]} | rest], heading}

          {nil, _} ->
            if String.starts_with?(raw, "#"), do: {acc, raw}, else: {acc, heading}
        end
      end)

    tasks |> Enum.reverse() |> Enum.map(&%{&1 | notes: Enum.reverse(&1.notes)})
  end

  @doc """
  The numbered task a top-level line of `tasks.md` opens, as
  `Gatehouse.OpenSpec.Tasks.line/1` reads it, or `nil` for any other line,
  an indented one or one with no text included.
  """
  @spec task_line(String.t()) :: Tasks.line() | nil
  def task_line(raw) do
    case Tasks.line(raw) do
      %{indent: 0, id: id, text: text} = line when is_binary(id) and text != "" -> line
      _other -> nil
    end
  end

  defp blank?(value), do: value in [nil, ""]

  defp wildcard(root, pattern) do
    root
    |> Path.join(pattern)
    |> Path.wildcard()
    |> Enum.filter(&File.regular?/1)
    |> Enum.map(&Path.relative_to(&1, root))
    |> Enum.sort()
  end
end
