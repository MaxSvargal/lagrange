defmodule Gatehouse.OpenSpec.PersonMigration do
  @moduledoc """
  Brings the open changes to the person-file layout and the SCR vocabulary
  (`verification/FR-1122`): an SCR's old status becomes one of the four
  words with its decision section, a patch outside `person/` moves there
  with `git mv` and its references follow, and a legacy task marker names
  a person file. `plan/1` computes the edits; `write/2` makes them, one
  commit per change. A second run finds nothing to do.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.{Metadata, PersonFiles, Tree}
  alias Gatehouse.OpenSpec.PersonMigration.{Scr, Tasks}

  @type edit ::
          {:move, String.t(), String.t()}
          | {:write, String.t(), String.t(), String.t()}
  @type change_plan :: %{
          change: String.t(),
          dir: String.t(),
          edits: [edit()],
          needs_person: [String.t()],
          needs_recommendation: [String.t()]
        }

  @doc "The edits each open change under `root` needs, in change order; `[]` when none does."
  @spec plan(Path.t()) :: [change_plan()]
  def plan(root) do
    settings = Gatehouse.OpenSpec.settings(root)
    statuses = settings[:scr_statuses] || %{}

    for change <- Tree.load(root, settings).changes,
        plan = change_plan(root, change, statuses, settings[:person_markers]),
        plan.edits != [] or plan.needs_person != [],
        do: plan
  end

  defp change_plan(root, change, statuses, markers) do
    radius = Metadata.text(change.metadata, "blast_radius")
    radius = if radius in ~w(contained coupled critical), do: radius, else: "coupled"
    {moves, renames, taken} = patches(root, change.dir, numbers(root, change.dir))
    {scr_edits, needs_person} = scrs(root, change, statuses, renames)
    files = text_files(root, change.dir)

    contents =
      Map.new(files, fn path ->
        {path, rewrite_references(File.read!(Path.join(root, path)), change.dir, renames)}
      end)

    {contents, actions, unrecommended} = rewrite_tasks(change, contents, taken, radius, markers)

    %{
      change: change.id,
      dir: change.dir,
      edits:
        scr_edits ++
          Enum.map(moves, fn {from, to} -> {:move, from, to} end) ++
          manifests(root, moves, radius) ++ rewrites(root, files, contents) ++ actions,
      needs_person: needs_person,
      needs_recommendation:
        for({from, to} <- moves, not recommended?(File.read!(Path.join(root, from))), do: to) ++
          unrecommended
    }
  end

  defp rewrite_tasks(change, contents, taken, radius, markers) do
    case change.tasks_path && contents[change.tasks_path] do
      nil ->
        {contents, [], []}

      body ->
        {body, actions, needs} = Tasks.rewrite(body, change, taken, radius, markers)
        {Map.put(contents, change.tasks_path, body), actions, needs}
    end
  end

  defp manifests(root, moves, radius) do
    for {from, to} <- moves,
        text = File.read!(Path.join(root, from)),
        new = patch_manifest(text, radius),
        new != text,
        do: {:write, to, new, "add the manifest lines"}
  end

  defp rewrites(root, files, contents) do
    for path <- files,
        new = contents[path],
        new != File.read!(Path.join(root, path)),
        do: {:write, path, new, "rewrite references and markers"}
  end

  defp recommended?(text) do
    PersonFiles.manifest(text, :patch)["Recommended"] not in [nil, "", "none"]
  end

  defp scrs(root, change, statuses, renames) do
    results =
      for path <- wildcard(root, Path.join(change.dir, "scr/*.md")),
          text = File.read!(Path.join(root, path)),
          moved = rewrite_references(text, change.dir, renames),
          do: {path, text, moved, Scr.migrate(moved, statuses)}

    edits =
      for {path, text, moved, result} <- results,
          edit <- scr_edit(path, text, moved, result),
          do: edit

    needs = for {path, _text, _moved, {_new, _from, _to, true}} <- results, do: path
    {edits, needs}
  end

  defp scr_edit(path, text, moved, :keep),
    do: if(moved == text, do: [], else: [{:write, path, moved, "rewrite references"}])

  defp scr_edit(path, _text, _moved, {new, from, to, _needs?}),
    do: [{:write, path, new, "#{from} -> #{to}"}]

  defp numbers(root, dir) do
    for path <- PersonFiles.files(root, dir),
        [_, n] <- [Regex.run(~r/^(\d{3})-/, Path.basename(path))],
        into: MapSet.new(),
        do: String.to_integer(n)
  end

  defp patches(root, dir, taken) do
    strays =
      for path <- wildcard(root, Path.join(dir, "**/*.{patch,diff}")),
          not String.starts_with?(path, Path.join(dir, "person/")),
          do: path

    {moves, taken} =
      Enum.map_reduce(strays, taken, fn path, taken ->
        {name, taken} = Tasks.numbered(taken, Path.basename(path))
        {{path, Path.join([dir, "person", name])}, taken}
      end)

    renames =
      for {from, to} <- moves,
          do: {Path.relative_to(from, dir), Path.relative_to(to, dir)}

    {moves, renames, taken}
  end

  defp patch_manifest(text, radius) do
    manifest = PersonFiles.manifest(text, :patch)

    missing =
      [
        manifest["Recommended"] in [nil, ""] && "Recommended: none",
        manifest["Blast-radius"] in [nil, ""] && "Blast-radius: #{radius}"
      ]
      |> Enum.filter(&is_binary/1)

    cond do
      missing == [] ->
        text

      manifest == %{} and String.starts_with?(text, ["diff --git", "---"]) ->
        Enum.join(missing, "\n") <> "\n\n" <> text

      true ->
        lines = String.split(text, "\n")

        head =
          Enum.take_while(lines, fn line ->
            String.trim(line) != "" and not String.starts_with?(line, ["diff --git", "---"])
          end)

        Enum.join(head ++ missing ++ Enum.drop(lines, length(head)), "\n")
    end
  end

  defp rewrite_references(text, dir, renames) do
    Enum.reduce(renames, text, fn {from, to}, text ->
      text
      |> String.replace(Path.join(dir, from), Path.join(dir, to))
      |> then(&Regex.replace(~r/(?<![\w.\/-])#{Regex.escape(from)}(?![\w-])/, &1, to))
    end)
  end

  @doc "The plan as the lines a dry run prints."
  @spec render([change_plan()]) :: String.t()
  def render([]), do: "nothing to migrate"

  def render(plans) do
    Enum.map_join(plans, "\n\n", fn plan ->
      edits =
        for edit <- plan.edits do
          case edit do
            {:move, from, to} -> "  move #{from} -> #{to}"
            {:write, path, _text, what} -> "  #{what}: #{path}"
          end
        end

      needs =
        for(path <- plan.needs_person, do: "  needs a person: #{path} (By: or Date: missing)") ++
          for path <- plan.needs_recommendation, do: "  needs a recommendation: #{path}"

      Enum.join([plan.change | edits ++ needs], "\n")
    end)
  end

  @doc """
  Makes each plan's edits under `root` and commits them, one commit per
  change; refuses when the changes folder holds uncommitted edits.
  """
  @spec write(Path.t(), [change_plan()]) :: :ok | {:error, String.t()}
  def write(root, plans) do
    changes = Tree.changes_dir(Gatehouse.OpenSpec.settings(root)[:root])

    case git(root, ["status", "--porcelain", "--", changes]) do
      {:ok, ""} ->
        Enum.each(plans, &write_change(root, &1))

      {:ok, dirty} ->
        {:error, "commit or set aside the edits under #{changes} first:\n#{dirty}"}

      {:error, out} ->
        {:error, out}
    end
  end

  defp write_change(root, plan) do
    for {:move, from, to} <- plan.edits do
      File.mkdir_p!(Path.join(root, Path.dirname(to)))
      {:ok, _} = git(root, ["mv", from, to])
    end

    for {:write, path, text, _what} <- plan.edits do
      File.mkdir_p!(Path.join(root, Path.dirname(path)))
      File.write!(Path.join(root, path), text)
    end

    written = for {:write, path, _text, _what} <- plan.edits, uniq: true, do: path
    moved = for {:move, from, to} <- plan.edits, path <- [from, to], do: path
    if written -- moved != [], do: {:ok, _} = git(root, ["add", "--" | written -- moved])
    message = "Migrate #{plan.change} to person files and SCR statuses"
    {:ok, _} = git(root, ["commit", "-q", "-m", message, "--" | Enum.uniq(moved ++ written)])
    :ok
  end

  defp text_files(root, dir) do
    for path <- wildcard(root, Path.join(dir, "**/*")),
        Path.extname(path) in [".md", ".yaml", ".yml", ".txt"],
        Path.basename(path) != "contract.yaml",
        not String.starts_with?(path, Path.join(dir, "specs/")),
        not String.starts_with?(path, Path.join(dir, "scr/")),
        do: path
  end

  defp wildcard(root, pattern) do
    root
    |> Path.join(pattern)
    |> Path.wildcard(match_dot: false)
    |> Enum.filter(&File.regular?/1)
    |> Enum.map(&Path.relative_to(&1, root))
    |> Enum.sort()
  end

  defp git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      {out, _} -> {:error, out}
    end
  end
end
