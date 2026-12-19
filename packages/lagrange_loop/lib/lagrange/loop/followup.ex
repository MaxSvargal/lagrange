defmodule Lagrange.Loop.Followup do
  @moduledoc """
  The follow-up drafts the runner wrote (`coding-loop/FR-041`), as the
  run table records them: which changes on the base are follow-ups, for
  the watch's backlog limit and the inbox. The rest of a change that waits
  elsewhere (`coding-loop/FR-10298`): when every open task is deferred by
  `{later:}` or held on another change, the held tasks move into a
  generated draft `<change>-followup` that depends on the holders, so the
  change itself can be archived.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Gatehouse.OpenSpec.Tasks
  alias Lagrange.Loop.Store.Event

  @dropped ~r/^(status|created|depends_on|origin|skip_specs|approved_by|hold|hold_by|hold_kind|deferred):.*\n?/m

  @doc "The changes among `rows` that the run table records as follow-ups of `root`."
  @spec open(Path.t(), [map()]) :: MapSet.t()
  def open(root, rows) do
    recorded = recorded(root)
    rows |> Enum.map(& &1.id) |> Enum.filter(&Map.has_key?(recorded, &1)) |> MapSet.new()
  end

  @doc "Each follow-up the run table records in `root`: draft change => its record."
  @spec recorded(Path.t()) :: %{String.t() => map()}
  def recorded(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == "followup")
    |> Ash.read!()
    |> Map.new(&{&1.data["draft"], &1.data})
  end

  @doc """
  The open tasks of `tasks` that move, given the task ids `held` on another
  change: the held ones, when at least one task is ticked and every open
  task is deferred or held, else `[]`. A deferred task stays, listed in the
  archived change (`verification/FR-9167`).
  """
  @spec rest([Tasks.task()], [String.t()]) :: [Tasks.task()]
  def rest(tasks, held) do
    {moved, other} =
      tasks |> Enum.reject(&(&1.box == :ticked)) |> Enum.split_with(&(&1.id in held))

    if Enum.any?(tasks, &(&1.box == :ticked)) and Enum.all?(other, &Tasks.deferred?/1),
      do: moved,
      else: []
  end

  @doc """
  Writes the follow-up of `change` under `changes` in `root` holding
  `moved`, depending on `holders`, and removes those tasks from the change's
  `tasks.md`. The follow-up's id.
  """
  @spec write(Path.t(), String.t(), String.t(), [Tasks.task()], [String.t()]) :: String.t()
  def write(root, changes, change, moved, holders) do
    dir = Path.join([root, changes, change])
    body = File.read!(Path.join(dir, "tasks.md"))
    lines = String.split(body, "\n")
    taken = MapSet.new(Enum.flat_map(moved, &block(lines, &1.line)))

    {out, kept} =
      lines
      |> Enum.with_index(1)
      |> Enum.split_with(fn {_, n} -> MapSet.member?(taken, n) end)

    id = free(root, changes, change <> "-followup", 1)
    to = Path.join([root, changes, id])
    File.mkdir_p!(to)
    File.write!(Path.join(dir, "tasks.md"), Enum.map_join(kept, "\n", &elem(&1, 0)))
    File.write!(Path.join(to, ".openspec.yaml"), metadata(dir, holders))

    File.write!(Path.join(to, "proposal.md"), """
    ## Why

    The rest of `#{change}`: its tasks held on #{Enum.join(holders, ", ")} (`coding-loop/FR-10298`). `#{change}` was archived without them.

    ## What Changes

    - The tasks of `#{change}` that waited on another change, moved unchanged.
    """)

    File.write!(
      Path.join(to, "tasks.md"),
      "## 1. The rest of #{change}\n\n" <> Enum.map_join(out, "\n", &elem(&1, 0)) <> "\n"
    )

    id
  end

  defp block(lines, first) do
    rest =
      lines
      |> Enum.drop(first)
      |> Enum.take_while(&(Tasks.line(&1) == nil and &1 =~ ~r/^\s+\S/))

    Enum.to_list(first..(first + length(rest)))
  end

  defp free(root, changes, id, n) do
    name = if n == 1, do: id, else: "#{id}-#{n}"

    if File.exists?(Path.join([root, changes, name])),
      do: free(root, changes, id, n + 1),
      else: name
  end

  defp metadata(dir, holders) do
    kept =
      case File.read(Path.join(dir, ".openspec.yaml")) do
        {:ok, text} -> Regex.replace(@dropped, text, "")
        {:error, _} -> "schema: lagrange\n"
      end

    String.trim_trailing(kept) <>
      "\ncreated: #{Date.utc_today()}\nstatus: draft\ndepends_on: [#{Enum.join(holders, ", ")}]\norigin: agent\nskip_specs: true\n"
  end
end
