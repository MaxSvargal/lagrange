defmodule Gatehouse.OpenSpec.Status do
  @moduledoc """
  A change's `status:` says what state it is in: it is present, in the
  `statuses:` vocabulary, and not `draft` beside a ticked task. `fix/2`
  makes the mechanical moves only: each `renames:` entry, and `draft` ->
  `in-progress` where a box is ticked. A missing `status:` needs a person.
  A tree with no change, open or archived, is an advisory finding
  (`verification/FR-1001`). A `depends_on` cycle, a dependency that names
  no change on the tree or in the archive index, and, when `openspec:
  [streams:]` is set, a `stream:` it does not list are findings
  (`verification/FR-1012`). A `depends_on` edge to an open change that the
  change neither cites nor names in its proposal is an advisory finding,
  and `drop_unbacked/3` removes it (`verification/FR-1294`). Under `GATEHOUSE_ACTOR=agent`, a diff against
  the base that sets a change to `approved`, or adds a change born past `draft`, is a finding (`verification/FR-1009`).
  A diff that adds `depends_on` edges taking the waiting share or the longest chain above its
  ceiling is a finding naming those edges: blocking under `GATEHOUSE_ACTOR=agent`, advisory
  for anyone else (`chain_findings/3`, `verification/FR-1295`).
  A top-level `.openspec.yaml` key outside `metadata_keys/1`, a bad `hold:` or
  `hold_by:`, and a `{hold:}` or `{skip:}` marker with no reason are findings
  (`verification/FR-1271`), as is a `{later:}` marker with no reason
  (`verification/FR-9167`) or, on an open task, one whose first word names no
  open change and no file (`verification/FR-10632`). Under `GATEHOUSE_ACTOR` `agent` or `runner`, a diff
  that places or lifts a hold is a finding (`hold_findings/3`, `verification/FR-1272`).

  A task carrying `{operator: <what>}` waits on the operator: `waiting/1` lists
  it apart from open work, and a marker with no text is a finding. Its open
  count leaves out the tasks deferred by `{later:}` and gives them apart
  (`verification/FR-9167`).
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.{ArchiveIndex, Chains, DependencyMet, Later, Metadata, Roadmap, Tree}

  @operator ~r/\s*\{operator:(?<what>[^}]*)\}/

  @impl true
  def findings(root) do
    settings = Gatehouse.OpenSpec.settings(root)
    tree = Tree.load(root, settings)

    actor = Gatehouse.Actor.current()
    base = Gatehouse.Base.ref(root)

    tree_findings(tree, settings) ++
      approval_findings(tree, actor, base) ++
      hold_findings(tree, actor, base) ++ chain_findings(tree, actor, base)
  end

  @doc """
  `verification/FR-1272`: for an `:agent` or `:runner` actor, each `hold:`
  or `hold_by:` line of a change's `.openspec.yaml`, and each `{hold:}` or
  `{skip:}` task marker of its `tasks.md`, that the diff against `base`
  adds, changes or removes, as a finding naming `mix lagrange.loop hold` or
  `unhold`. Any other actor, or a base git cannot read, finds nothing.
  """
  @spec hold_findings(Tree.t(), Gatehouse.Actor.t(), String.t()) :: [Finding.t()]
  def hold_findings(%Tree{} = tree, actor, base) when actor in [:agent, :runner] do
    case Gatehouse.Base.changes(tree.root, base) do
      {:ok, changes} ->
        touched = MapSet.new(changes, &elem(&1, 1))

        for change <- tree.changes,
            {path, now, before} <- [
              {change.yaml_path, hold_keys(change.metadata),
               hold_keys_at(tree.root, base, change.yaml_path)},
              {change.tasks_path, task_holds(change.tasks),
               task_holds_at(tree.root, base, change.tasks_path)}
            ],
            path in touched,
            line <- moved_lines(before, now) do
          verb = if line in now, do: "hold", else: "unhold"

          %Finding{
            rule: "change hold",
            file: path,
            message:
              "#{change.id}: the #{actor}'s diff #{if line in now, do: "adds", else: "removes"} " <>
                "`#{line}`; a person or the orchestrator runs `mix lagrange.loop #{verb}`"
          }
        end

      {:error, _} ->
        []
    end
  end

  def hold_findings(%Tree{}, _actor, _base), do: []

  defp moved_lines(before, now), do: Enum.uniq((before -- now) ++ (now -- before))

  defp hold_keys(nil), do: []

  defp hold_keys(metadata) do
    for key <- ["hold", "hold_by"],
        Map.has_key?(metadata, key),
        do: "#{key}: #{Metadata.text(metadata, key)}"
  end

  defp hold_keys_at(root, base, path) do
    with {:ok, text} <- Gatehouse.Base.show(root, base, path),
         {:ok, metadata} <- Metadata.parse(text) do
      hold_keys(metadata)
    else
      _ -> []
    end
  end

  defp task_holds(body) do
    for task <- Gatehouse.OpenSpec.Tasks.parse(body),
        %{kind: kind, reason: reason} <- Gatehouse.OpenSpec.Tasks.holds(task.text),
        do: "#{task.id} {#{kind}: #{reason}}"
  end

  defp task_holds_at(root, base, path) do
    case Gatehouse.Base.show(root, base, path) do
      {:ok, text} -> task_holds(text)
      :error -> []
    end
  end

  @chain_labels [waiting_share: "waiting share", longest_chain: "longest chain"]

  @doc """
  `verification/FR-1295`: for each ceiling of `Chains.ceilings/1` that the
  tree's figure is above, and that the figure without the `depends_on` edges
  the diff against `base` adds is not, a finding naming the figure, the
  ceiling and those edges. Blocking for an `:agent`, advisory for anyone
  else; a diff that adds no edge, or a base git cannot read, finds nothing.
  """
  @spec chain_findings(Tree.t(), Gatehouse.Actor.t(), String.t()) :: [Finding.t()]
  def chain_findings(%Tree{} = tree, actor, base) do
    ceilings = Chains.ceilings(tree.root)

    case added_edges(tree, base) do
      edges when edges == [] or ceilings == %{waiting_share: nil, longest_chain: nil} ->
        []

      edges ->
        settings = Gatehouse.OpenSpec.settings(tree.root)
        now = Chains.figures(Roadmap.build(tree.root, settings), :met)
        before = Chains.figures(Roadmap.build(tree.root, settings, without: edges), :met)
        added = Enum.map_join(edges, ", ", fn {change, dep} -> "#{change} -> #{dep}" end)

        for {figure, file} <- Chains.ceiling_files(tree.root),
            ceiling = ceilings[figure],
            ceiling != nil,
            value = Chains.value(now, figure),
            value > ceiling and value > Chains.value(before, figure) do
          unit = if figure == :waiting_share, do: "%", else: ""

          %Finding{
            rule: "dependency chains",
            file: file,
            advisory: actor != :agent,
            message:
              "#{@chain_labels[figure]} #{value}#{unit} is above its ceiling #{ceiling}#{unit}; " <>
                "the diff adds #{added}; cite what each edge needs from its dependency, or drop it"
          }
        end
    end
  end

  defp added_edges(tree, base) do
    case Gatehouse.Base.changes(tree.root, base) do
      {:ok, changes} ->
        touched = MapSet.new(changes, &elem(&1, 1))

        for change <- tree.changes,
            MapSet.member?(touched, change.yaml_path),
            dep <-
              Metadata.names(change.metadata, "depends_on") -- deps_at(tree.root, base, change),
            do: {change.id, dep}

      {:error, _} ->
        []
    end
  end

  defp deps_at(root, base, change) do
    with {:ok, text} <- Gatehouse.Base.show(root, base, change.yaml_path),
         {:ok, metadata} <- Metadata.parse(text) do
      Metadata.names(metadata, "depends_on")
    else
      _ -> []
    end
  end

  # For an `:agent` actor, each change whose `status:` reads `approved` and
  # did not where HEAD left the `base` ref (`Gatehouse.Base`), and each
  # change the diff adds past `draft`: an agent's diff never approves a
  # change (`verification/FR-1009`). Only a
  # `.openspec.yaml` the diff touches can differ from the base. Any other
  # actor, or a base HEAD shares no commit with, finds nothing.
  @doc false
  @spec approval_findings(Tree.t(), Gatehouse.Actor.t(), String.t()) :: [Finding.t()]
  def approval_findings(%Tree{} = tree, :agent, base) do
    case Gatehouse.Base.changes(tree.root, base) do
      {:ok, changes} -> approvals(tree, base, MapSet.new(changes, &elem(&1, 1)))
      {:error, _} -> []
    end
  end

  def approval_findings(%Tree{}, _actor, _base), do: []

  defp approvals(tree, base, touched) do
    for change <- tree.changes,
        change.yaml_path in touched,
        status = Metadata.text(change.metadata, "status"),
        before = status_at(tree.root, base, change.yaml_path),
        finding = approval_finding(change, status, before, base) do
      finding
    end
  end

  defp approval_finding(change, status, "absent", _base) when status != "draft" do
    finding(
      change,
      "#{change.id}: an agent's diff adds a change born `#{status}`; " <>
        "a change is born `draft`, and a person or the orchestrator approves it " <>
        "with `mix gatehouse.openspec.approve`"
    )
  end

  defp approval_finding(change, "approved", before, base) when before != "approved" do
    finding(
      change,
      "#{change.id}: an agent's diff sets `status: approved` (#{before} at #{base}); " <>
        "a person or the orchestrator approves it with `mix gatehouse.openspec.approve`"
    )
  end

  defp approval_finding(_change, _status, _before, _base), do: nil

  defp finding(change, message),
    do: %Finding{rule: "change status", file: change.yaml_path, message: message}

  defp status_at(root, base, path) do
    with {:ok, text} <- Gatehouse.Base.show(root, base, path),
         {:ok, metadata} <- Metadata.parse(text) do
      Metadata.text(metadata, "status") || "no status"
    else
      _ -> "absent"
    end
  end

  @doc "The offenders of an already read `tree`, as findings."
  @spec tree_findings(Tree.t(), keyword()) :: [Finding.t()]
  def tree_findings(%Tree{} = tree, settings \\ Gatehouse.OpenSpec.settings()) do
    status =
      for row <- offenders(tree, settings),
          do: %Finding{rule: "change status", file: row.file, message: reason(row, settings)}

    read_none(tree) ++
      status ++
      graph_findings(tree, settings) ++
      marker_findings(tree) ++
      metadata_findings(tree, settings) ++ unbacked_findings(tree, settings)
  end

  @metadata_keys ~w(schema id status created priority capabilities depends_on blast_radius
                    autonomy level stream exclusive milestone plan origin hold hold_by hold_kind guards
                    skip_specs version goal metric migration deferred land)

  @doc """
  The top-level keys a change's `.openspec.yaml` may carry: the dialect's
  and the product's `openspec: [metadata_keys:]` (`verification/FR-1271`).
  """
  @spec metadata_keys(keyword()) :: [String.t()]
  def metadata_keys(settings),
    do: @metadata_keys ++ Enum.map(settings[:metadata_keys] || [], &to_string/1)

  @doc """
  `verification/FR-1271`: an unknown top-level key of an open change's
  `.openspec.yaml`, with the nearest known key, and a bad `hold:`,
  `hold_by:` or `land:` value (`coding-loop/FR-10311`), each as a finding.
  """
  @spec metadata_findings(Tree.t(), keyword()) :: [Finding.t()]
  def metadata_findings(%Tree{} = tree, settings) do
    known = metadata_keys(settings)

    for change <- tree.changes,
        metadata = change.metadata || %{},
        message <- unknown_keys(metadata, known) ++ hold_values(metadata) do
      %Finding{
        rule: "change metadata",
        file: change.yaml_path,
        message: "#{change.id}: #{message}"
      }
    end
  end

  defp unknown_keys(metadata, known) do
    for key <- metadata |> Map.keys() |> Enum.map(&to_string/1) |> Enum.sort(),
        key not in known do
      nearest = Enum.max_by(known, &String.jaro_distance(&1, key))

      "unknown key `#{key}` (nearest known: `#{nearest}`); " <>
        "a product adds its own keys through `openspec: [metadata_keys:]`"
    end
  end

  defp hold_values(metadata) do
    hold = Map.get(metadata, "hold")
    by = Map.get(metadata, "hold_by")

    [
      if(Map.has_key?(metadata, "land") and Map.get(metadata, "land") != "whole",
        do: "`land:` takes the one value `whole`"
      ),
      if(Map.has_key?(metadata, "hold") and not (is_binary(hold) and String.trim(hold) != ""),
        do: "`hold:` must be a non-empty reason"
      ),
      if(Map.has_key?(metadata, "hold_by") and by not in ["person", "orchestrator"],
        do: "`hold_by: #{by}` is neither `person` nor `orchestrator`"
      ),
      if(Map.has_key?(metadata, "hold_by") and not Map.has_key?(metadata, "hold"),
        do: "`hold_by:` is set without a `hold:`"
      )
    ]
    |> Enum.reject(&is_nil/1)
  end

  # verification/FR-1294: an unbacked edge warns, never refuses.
  defp unbacked_findings(tree, settings) do
    for edge <- DependencyMet.unbacked(tree, settings) do
      %Finding{
        rule: "unbacked dependency",
        file: edge.change.yaml_path,
        advisory: true,
        message: unbacked_message(edge)
      }
    end
  end

  @doc "The line naming an unbacked edge of `DependencyMet.unbacked/2`."
  @spec unbacked_message(map()) :: String.t()
  def unbacked_message(%{change: change, dependency: dep, anchors: anchors}) do
    has =
      case Enum.map(anchors.ids, &"`#{&1}`") ++ Enum.map(anchors.modules, &"`#{&1}`") do
        [] ->
          "no requirement or module"

        names when length(names) > 6 ->
          Enum.join(Enum.take(names, 6), ", ") <> " and #{length(names) - 6} more"

        names ->
          Enum.join(names, ", ")
      end

    "#{change.id} depends on #{dep}, but cites nothing of #{dep} and its proposal does not name it " <>
      "(#{dep} has #{has}); `mix gatehouse.openspec.status --fix` drops the edge"
  end

  @doc """
  Drops each unbacked edge of `tree` from its change's `depends_on` with
  `Metadata.put!/3`, leaving every other line as it was, and returns the
  dropped edges as `{change, dependency}`.
  """
  @spec drop_unbacked(Path.t(), Tree.t(), keyword()) :: [{String.t(), String.t()}]
  def drop_unbacked(root, %Tree{} = tree, settings) do
    tree
    |> DependencyMet.unbacked(settings)
    |> Enum.group_by(& &1.change)
    |> Enum.flat_map(fn {change, edges} ->
      dropped = Enum.map(edges, & &1.dependency)
      kept = Metadata.names(change.metadata, "depends_on") -- dropped
      Metadata.put!(Path.join(root, change.yaml_path), "depends_on", kept)
      for dep <- dropped, do: {change.id, dep}
    end)
    |> Enum.sort()
  end

  defp graph_findings(tree, settings) do
    graph = Roadmap.graph(tree, ArchiveIndex.changes(tree.root), rule: :archived)
    yaml = Map.new(tree.changes, &{&1.id, &1.yaml_path})

    cycles =
      for [first | _] = cycle <- Roadmap.cycles(graph) do
        steps =
          Enum.zip_with(cycle, tl(cycle) ++ [first], &"#{&1} depends on #{&2}")

        %Finding{
          rule: "change dependencies",
          file: yaml[first],
          message: "a dependency cycle: " <> Enum.join(steps, ", ")
        }
      end

    dangling =
      for {id, dep} <- graph.dangling do
        %Finding{
          rule: "change dependencies",
          file: yaml[id],
          message:
            "#{id} depends on #{dep}, which names no change on the tree or in the archive index"
        }
      end

    cycles ++ dangling ++ stream_findings(tree, settings[:streams], yaml)
  end

  defp stream_findings(_tree, nil, _yaml), do: []

  defp stream_findings(tree, streams, yaml) do
    streams = Enum.map(streams, &to_string/1)

    for change <- tree.changes,
        stream = Metadata.text(change.metadata, "stream"),
        stream not in streams do
      %Finding{
        rule: "change stream",
        file: yaml[change.id],
        message:
          "#{change.id}: stream #{stream} is not one of #{Enum.join(streams, ", ")} (openspec: [streams:])"
      }
    end
  end

  defp read_none(tree) do
    archive = Path.join([tree.root, Tree.changes_dir(tree.dir), "archive", "*"])

    if tree.entries == [] and Path.wildcard(archive) == [],
      do: [
        %Finding{
          rule: "change status",
          file: Tree.changes_dir(tree.dir),
          advisory: true,
          message: "read 0 changes: none open and none archived"
        }
      ],
      else: []
  end

  @doc false
  @spec marker_findings(Tree.t()) :: [Finding.t()]
  def marker_findings(%Tree{} = tree) do
    operator =
      for change <- tree.changes,
          %{text: text} <- tasks(change.tasks),
          operator_what(text) == "" do
        %Finding{
          rule: "operator marker",
          file: change.tasks_path,
          message: "`#{strip_marker(text)}` carries `{operator: }` with no text"
        }
      end

    # verification/FR-1271: a `{hold:}` or `{skip:}` marker names its reason.
    held =
      for change <- tree.changes,
          %{text: text} <- tasks(change.tasks),
          %{kind: kind, reason: ""} <- Gatehouse.OpenSpec.Tasks.holds(text) do
        %Finding{
          rule: "change metadata",
          file: change.tasks_path,
          message: "`#{text}` carries `{#{kind}: }` with no reason"
        }
      end

    later =
      for change <- tree.changes,
          %{text: text, later: "" <> later, ticked?: false} <- tasks(change.tasks),
          Later.target(later, tree.root, Tree.changes_dir(tree.dir)) in [
            nil,
            {:change, change.id}
          ] do
        %Finding{
          rule: "change metadata",
          file: change.tasks_path,
          message:
            if(later == "",
              do: "`#{text}` carries `{later: }` with no reason",
              else:
                "`#{text}` carries `{later: #{later}}`, whose first word names no open change and no file of the repository"
            )
        }
      end

    operator ++ held ++ later
  end

  @doc false
  @spec waiting(Tree.t()) :: [
          %{
            id: String.t(),
            operator: [map()],
            open: non_neg_integer(),
            deferred: non_neg_integer()
          }
        ]
  def waiting(%Tree{} = tree) do
    for change <- tree.changes,
        {later, unticked} =
          change.tasks |> tasks() |> Enum.reject(& &1.ticked?) |> Enum.split_with(& &1.later),
        unticked = Enum.map(unticked, & &1.text),
        unticked != [] or later != [] do
      operator =
        for text <- unticked,
            what = operator_what(text),
            what != "",
            do: %{task: strip_marker(text), what: what}

      %{
        id: change.id,
        operator: operator,
        open: length(unticked) - length(operator),
        deferred: length(later)
      }
    end
  end

  defp operator_what(text) do
    case Regex.named_captures(@operator, text) do
      nil -> nil
      %{"what" => what} -> String.trim(what)
    end
  end

  defp strip_marker(text), do: String.replace(text, @operator, "")

  defp tasks(body) do
    for %{box: box} = task <- Gatehouse.OpenSpec.Tasks.parse(body), box != :in_progress do
      %{
        ticked?: box == :ticked,
        later: task.markers["later"],
        text: Enum.join(Enum.reject([task.id, task.text], &(&1 in [nil, ""])), " ")
      }
    end
  end

  @doc "Each change of `tree` with its status, ticked flag and verdict."
  def rows(%Tree{} = tree, settings \\ Gatehouse.OpenSpec.settings()) do
    for change <- tree.changes do
      status = Metadata.text(change.metadata, "status")
      ticked? = ticked?(change.tasks)

      verdict =
        if change.metadata_error,
          do: {:unreadable, change.metadata_error},
          else: verdict(status, ticked?, settings)

      %{id: change.id, file: change.yaml_path, status: status, ticked?: ticked?, verdict: verdict}
    end
  end

  @doc "The rows of `tree` whose verdict is not `:ok`."
  def offenders(tree, settings \\ Gatehouse.OpenSpec.settings()),
    do: Enum.reject(rows(tree, settings), &(&1.verdict == :ok))

  defp ticked?(nil), do: false

  defp ticked?(body), do: Enum.any?(Gatehouse.OpenSpec.Tasks.parse(body), &(&1.box == :ticked))

  @doc """
  `:missing` when the field is absent, `:off_vocabulary` when it is a word
  `renames:` rewrites, `:unknown` when it is outside the vocabulary,
  `:draft_with_work` when it says `draft` beside a ticked box, `:ok`
  otherwise.
  """
  def verdict(status, ticked?, settings \\ Gatehouse.OpenSpec.settings())
  def verdict(nil, _ticked?, _settings), do: :missing

  def verdict(status, ticked?, settings) do
    cond do
      Map.has_key?(settings[:renames], status) -> :off_vocabulary
      status not in settings[:statuses] -> :unknown
      status == "draft" and ticked? -> :draft_with_work
      true -> :ok
    end
  end

  @doc """
  Rewrites each mechanical offender's `status:` line under `root` and
  returns the offenders left for a person.
  """
  def fix(root, offenders, settings \\ Gatehouse.OpenSpec.settings()) do
    Enum.flat_map(offenders, fn row ->
      case replacement(row, settings) do
        nil ->
          [row]

        status ->
          Metadata.put!(Path.join(root, row.file), "status", status)
          []
      end
    end)
  end

  @doc "The status `fix/3` writes for `row`, or `nil` when it needs a person."
  def replacement(%{verdict: :off_vocabulary, status: status} = row, settings) do
    renamed = Map.fetch!(settings[:renames], status)

    case verdict(renamed, row.ticked?, settings) do
      :draft_with_work -> "in-progress"
      _ -> renamed
    end
  end

  def replacement(%{verdict: :draft_with_work}, _settings), do: "in-progress"
  def replacement(_row, _settings), do: nil

  @doc "Why `row` fails, in words."
  def reason(row, settings \\ Gatehouse.OpenSpec.settings())
  def reason(%{verdict: :missing}, _settings), do: "no `status:` field"

  def reason(%{verdict: {:unreadable, why}}, _settings),
    do: "`.openspec.yaml` does not parse as YAML: #{why}"

  def reason(%{verdict: :off_vocabulary, status: s}, settings),
    do: "`#{s}` is not a state (was it #{Map.fetch!(settings[:renames], s)}?)"

  def reason(%{verdict: :unknown, status: s}, settings),
    do: "`#{s}` is not in the vocabulary #{Enum.join(settings[:statuses], " | ")}"

  def reason(%{verdict: :draft_with_work}, _settings), do: "`draft`, with work already ticked"
end
