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
  (`verification/FR-1012`). Under `GATEHOUSE_ACTOR=agent`, a diff against
  the base that sets a change to `approved` is a finding (`verification/FR-1009`).

  A task carrying `{operator: <what>}` waits on the operator: `waiting/1` lists
  it apart from open work, and a marker with no text is a finding.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.{ArchiveIndex, Metadata, Roadmap, Tree}

  @task_line ~r/^\s*- \[(?<box>[ xX])\]/
  @operator ~r/\s*\{operator:(?<what>[^}]*)\}/

  @impl true
  def findings(root) do
    settings = Gatehouse.OpenSpec.settings(root)
    tree = Tree.load(root, settings)

    tree_findings(tree, settings) ++
      approval_findings(tree, Gatehouse.Actor.current(), Gatehouse.Config.base(root))
  end

  # For an `:agent` actor, each change whose `status:` reads `approved` and
  # did not at the `base` ref: an agent's diff never approves a change
  # (`verification/FR-1009`). Any other actor, or a `base` git cannot
  # resolve, finds nothing.
  @doc false
  @spec approval_findings(Tree.t(), Gatehouse.Actor.t(), String.t()) :: [Finding.t()]
  def approval_findings(%Tree{} = tree, :agent, base) do
    approved = Enum.filter(tree.changes, &(Metadata.text(&1.metadata, "status") == "approved"))

    if approved != [] and git_ok?(tree.root, ["rev-parse", "--verify", "-q", base <> "^{commit}"]) do
      for change <- approved,
          before = status_at(tree.root, base, change.yaml_path),
          before != "approved" do
        %Finding{
          rule: "change status",
          file: change.yaml_path,
          message:
            "#{change.id}: an agent's diff sets `status: approved` (#{before} at #{base}); " <>
              "a person or the orchestrator approves it with `mix gatehouse.openspec.approve`"
        }
      end
    else
      []
    end
  end

  def approval_findings(%Tree{}, _actor, _base), do: []

  defp status_at(root, base, path) do
    with {text, 0} <-
           System.cmd("git", ["show", "#{base}:./#{path}"], cd: root, stderr_to_stdout: true),
         {:ok, metadata} <- Metadata.parse(text) do
      Metadata.text(metadata, "status") || "no status"
    else
      _ -> "absent"
    end
  end

  defp git_ok?(root, args),
    do: match?({_, 0}, System.cmd("git", args, cd: root, stderr_to_stdout: true))

  @doc "The offenders of an already read `tree`, as findings."
  @spec tree_findings(Tree.t(), keyword()) :: [Finding.t()]
  def tree_findings(%Tree{} = tree, settings \\ Gatehouse.OpenSpec.settings()) do
    status =
      for row <- offenders(tree, settings),
          do: %Finding{rule: "change status", file: row.file, message: reason(row, settings)}

    read_none(tree) ++ status ++ graph_findings(tree, settings) ++ marker_findings(tree)
  end

  defp graph_findings(tree, settings) do
    graph = Roadmap.graph(tree, ArchiveIndex.changes(tree.root))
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
    for change <- tree.changes,
        %{text: text} <- tasks(change.tasks),
        operator_what(text) == "" do
      %Finding{
        rule: "operator marker",
        file: change.tasks_path,
        message: "`#{strip_marker(text)}` carries `{operator: }` with no text"
      }
    end
  end

  @doc false
  @spec waiting(Tree.t()) :: [%{id: String.t(), operator: [map()], open: non_neg_integer()}]
  def waiting(%Tree{} = tree) do
    for change <- tree.changes,
        unticked = for(task <- tasks(change.tasks), not task.ticked?, do: task.text),
        unticked != [] do
      operator =
        for text <- unticked,
            what = operator_what(text),
            what != "",
            do: %{task: strip_marker(text), what: what}

      %{id: change.id, operator: operator, open: length(unticked) - length(operator)}
    end
  end

  defp operator_what(text) do
    case Regex.named_captures(@operator, text) do
      nil -> nil
      %{"what" => what} -> String.trim(what)
    end
  end

  defp strip_marker(text), do: String.replace(text, @operator, "")

  defp tasks(nil), do: []

  defp tasks(body) do
    body
    |> String.split("\n")
    |> Enum.reduce([], fn line, acc ->
      case {Regex.named_captures(@task_line, line), acc} do
        {%{"box" => box}, _} ->
          text = line |> String.replace(~r/^\s*- \[[ xX]\]\s*/, "") |> String.trim()
          [%{ticked?: String.downcase(box) == "x", text: text} | acc]

        {nil, [task | rest]} ->
          if String.match?(line, ~r/^\s+\S/),
            do: [%{task | text: task.text <> " " <> String.trim(line)} | rest],
            else: acc

        {nil, []} ->
          acc
      end
    end)
    |> Enum.reverse()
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

  defp ticked?(body) do
    body
    |> String.split("\n")
    |> Enum.any?(fn line ->
      case Regex.named_captures(@task_line, line) do
        %{"box" => box} -> String.downcase(box) == "x"
        nil -> false
      end
    end)
  end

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
