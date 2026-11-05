defmodule Gatehouse.OpenSpec.PersonQueue do
  @moduledoc """
  The decisions that belong to the person, derived from the repository
  (`verification/FR-1065` to `verification/FR-1068`): drafts the
  orchestrator may not approve, open SCRs, unticked attended tasks, patches
  waiting for a protected path, person files not yet done
  (`verification/FR-1118`), namespaces cited with no requirements, and
  debt rows ending within the window. A person file takes its reason from
  the task whose `{person: person/<file>}` marker names it, ticked or not.

  Each item is `%{id, type, anchor, reason, recommendation, command, due,
  covers, blast_radius, branches}` (`verification/FR-1120`): the radius is
  a person file's `Blast-radius:`, an SCR's `## Blast radius` first word,
  or the change's `blast_radius:` for an approval or a task, and `coupled`
  when the source names none. The id is a hash of the type and the anchor, so it holds while
  the anchor stays. An SCR or patch with `Covers: <anchor>` lines absorbs
  the items at those anchors: it is listed once, under their type when they
  share one, and names their ids in `covers`.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.{CitedIds, Escalation, Metadata, PersonFiles, ScrStatus, Tree}

  @types ~w(approve scr protected-edit external-action ownership deadline)
  @radii ~w(critical coupled contained)
  @reply ~s|Reply "all as recommended", or give the numbers you answer differently.|
  @protected ~r{\.gatehouse\.exs|\.githooks/|openspec/specs/|(?<!proposed/)contract\.yaml|principles\.md|openspec/config\.yaml}
  @attended ~r/^(\(attended|attended\b|\{person:)/i
  @decided ~r/^(Decision:\s*\S|Status:\s*(accepted|rejected|withdrawn|superseded|applied)\b)/im
  @until ~r/#.*\bowner:\s*(\S+)\s+until:\s*(\d{4}-\d{2}-\d{2})/

  @type item :: %{
          id: String.t(),
          type: String.t(),
          anchor: String.t(),
          reason: String.t(),
          recommendation: String.t() | nil,
          command: String.t() | nil,
          due: String.t() | nil,
          covers: [String.t()],
          blast_radius: String.t(),
          branches: [String.t()]
        }

  @doc """
  The open person items under `root`. `today:` (`Date.utc_today/0`) and
  `within:` (90 days) bound the debt rows that count as a deadline.
  `scope:` is `:all`, `:changes` (the items of the change folders) or
  `:repository` (ownership and deadlines). `settings:` replaces the
  `openspec:` section read under `root`, and `applied?:` answers whether a
  patch at a path relative to `root` is applied.
  """
  @spec items(Path.t(), keyword()) :: [item()]
  def items(root, opts \\ []) do
    settings = Keyword.get_lazy(opts, :settings, fn -> Gatehouse.OpenSpec.settings(root) end)
    scope = Keyword.get(opts, :scope, :all)
    applied? = Keyword.get(opts, :applied?, &applied?(root, &1))

    changes =
      if scope in [:all, :changes], do: change_items(root, settings, applied?), else: []

    repository =
      if scope in [:all, :repository] do
        today = Keyword.get_lazy(opts, :today, &Date.utc_today/0)

        ownership(root, settings) ++
          deadlines(root, Date.add(today, Keyword.get(opts, :within, 90)))
      else
        []
      end

    (changes ++ repository) |> fold() |> sort()
  end

  @doc "`items` by type, due date and anchor."
  @spec sort([map()]) :: [map()]
  def sort(items) do
    Enum.sort_by(
      items,
      &{Enum.find_index(@types, fn t -> t == &1.type end), &1.due || "~", &1.anchor}
    )
  end

  defp change_items(root, settings, applied?) do
    tree = Tree.load(root, settings)
    changes = Tree.changes_dir(settings[:root])
    scrs = scrs(root, changes, settings[:scr_statuses] || %{})
    patches = patches(root, changes, applied?)
    named = Enum.map(scrs ++ patches, &Path.basename(&1.anchor))

    approvals(root, settings, tree) ++
      scrs ++ patches ++ person_files(root, tree, applied?) ++ tasks(tree, named)
  end

  defp approvals(root, settings, tree) do
    for change <- tree.changes,
        Metadata.text(change.metadata, "status") == "draft",
        reasons = Escalation.reasons(root, settings, change),
        reasons != [] do
      item("approve", change.dir,
        reason: "the orchestrator may not approve it: " <> Enum.join(reasons, "; "),
        recommendation:
          recommended(read(root, Path.join(change.dir, "proposal.md"))) ||
            recommended(read(root, Path.join(change.dir, "design.md"))),
        command: "mix gatehouse.openspec.approve #{change.id} --commit",
        blast_radius: radius(Metadata.text(change.metadata, "blast_radius"))
      )
    end
  end

  defp scrs(root, changes, statuses) do
    for path <- wildcard(root, Path.join(changes, "*/scr/*.md")),
        text = read(root, path),
        open_scr?(text, statuses) do
      recommendation = recommended(text)

      item("scr", path,
        reason: title(text),
        recommendation: recommendation,
        command:
          if(recommendation,
            do: ~s|echo "Decision: accepted as recommended, $(date +%F)" >> #{path}|,
            else: "${EDITOR:-vi} #{path}"
          ),
        due: line(text, ~r/^Due:\s*(\d{4}-\d{2}-\d{2})/m),
        covers: lines(text, ~r/^Covers:\s*(\S+)/m),
        blast_radius: radius(line(text, ~r/^##\s+Blast radius\s+[`*_]*([A-Za-z]+)/mi))
      )
    end
  end

  defp open_scr?(text, statuses) do
    case ScrStatus.status(text, statuses) do
      {:ok, word} -> word == "proposed"
      _ -> not Regex.match?(@decided, text)
    end
  end

  defp patches(root, changes, applied?) do
    for pattern <- ["*/*.{patch,diff}", "*/patches/*.{patch,diff}"],
        path <- wildcard(root, Path.join(changes, pattern)),
        not applied?.(path) do
      text = read(root, path)
      targets = lines(text, ~r/^\+\+\+ b\/(\S+)/m) |> Enum.uniq() |> Enum.join(", ")

      item("protected-edit", path,
        reason: "a patch to #{targets} waits for a person",
        recommendation: recommended(text),
        command: "git apply #{path}",
        covers: lines(text, ~r/^Covers:\s*(\S+)/m),
        blast_radius: radius(PersonFiles.manifest(text, :patch)["Blast-radius"])
      )
    end
  end

  defp person_files(root, tree, applied?) do
    for change <- tree.changes,
        tasks = PersonFiles.tasks(change.tasks || ""),
        path <- PersonFiles.files(root, change.dir),
        kind = PersonFiles.kind(path),
        kind != nil,
        text = read(root, path),
        not done?(applied?, kind, path, text) do
      manifest = PersonFiles.manifest(text, kind)
      named = Path.relative_to(path, change.dir)

      reason =
        Enum.find_value(tasks, &(named in PersonFiles.marked(&1) && strip_marker(&1.text))) ||
          person_reason(kind, text)

      item(if(kind == :patch, do: "protected-edit", else: "external-action"), path,
        reason: shorten(reason),
        recommendation:
          if(manifest["Recommended"] in [nil, "", "none"], do: nil, else: manifest["Recommended"]),
        command: if(kind == :patch, do: "git apply #{path}", else: manifest["Command"]),
        due: manifest["Due"],
        covers: lines(text, ~r/^Covers:\s*(\S+)/m),
        blast_radius: radius(manifest["Blast-radius"])
      )
    end
  end

  defp done?(applied?, :patch, path, _text), do: applied?.(path)
  defp done?(_applied?, :action, _path, text), do: PersonFiles.done?(text)

  defp person_reason(:patch, text),
    do:
      "a patch to #{text |> lines(~r/^\+\+\+ b\/(\S+)/m) |> Enum.uniq() |> Enum.join(", ")} waits for a person"

  defp person_reason(:action, text),
    do: line(text, ~r/^#\s+(.+)$/m) || "an action waits for a person"

  defp strip_marker(text),
    do: text |> String.replace(~r/\s*\{person:[^}]*\}/, "") |> String.trim()

  defp applied?(root, path) do
    match?(
      {_, 0},
      System.cmd("git", ~w(apply --reverse --check) ++ [path], cd: root, stderr_to_stdout: true)
    )
  end

  defp tasks(tree, named) do
    for change <- tree.changes,
        change.tasks,
        task <- PersonFiles.tasks(change.tasks),
        not task.ticked?,
        %{number: number, text: text, notes: notes} = task,
        attended?(task),
        PersonFiles.marked(task) |> Enum.filter(&String.starts_with?(&1, "person/")) == [],
        not Enum.any?(named, &String.contains?(text, &1)) do
      item(
        if(Regex.match?(@protected, text), do: "protected-edit", else: "external-action"),
        "#{change.tasks_path}##{number}",
        reason: shorten(text),
        recommendation: Enum.find_value(notes, &recommended/1),
        command: Enum.find_value(notes, &line(&1, ~r/^Command:\s*`?([^`]+)`?/)),
        blast_radius: radius(Metadata.text(change.metadata, "blast_radius"))
      )
    end
  end

  defp attended?(task) do
    Regex.match?(@attended, task.text) or
      (task.heading != nil and task.heading =~ ~r/\(attended\)/i)
  end

  defp ownership(root, settings) do
    file = settings[:cited] || "cited"

    for {namespace, citations} <-
          root |> CitedIds.unheld() |> Enum.group_by(& &1.namespace) |> Enum.sort() do
      ids = citations |> Enum.map(& &1.id) |> Enum.uniq() |> Enum.sort()

      item("ownership", "#{file}##{namespace}",
        reason:
          "#{length(citations)} citations of #{length(ids)} #{namespace} ids no spec holds (#{ids |> Enum.take(3) |> Enum.join(", ")}#{if length(ids) > 3, do: ", ..."})",
        command: "mix gatehouse.openspec.cited"
      )
    end
  end

  defp deadlines(root, last) do
    ratchets = Gatehouse.Bookkeeping.settings(root).ratchets

    globs =
      for {_regex, globs, options} <- ratchets,
          options[:debt] == true,
          glob <- globs,
          do: ":(glob)" <> glob

    for path <- ls_files(root, globs),
        Enum.find_value(ratchets, fn {regex, _, options} ->
          Regex.match?(regex, path) && options
        end)[:debt],
        rows = due_rows(read(root, path), last),
        rows != [] do
      dates = Enum.map(rows, &elem(&1, 1))
      owners = rows |> Enum.map(&elem(&1, 0)) |> Enum.uniq() |> Enum.join(", ")
      {first, final} = Enum.min_max(dates)

      item("deadline", path,
        reason: "#{length(rows)} debt rows of #{owners} end #{first}..#{final}",
        command: "mix gatehouse.step bookkeeping.debt",
        due: first
      )
    end
  end

  defp due_rows(text, last) do
    for line <- String.split(text, "\n"),
        [_, owner, until] <- [Regex.run(@until, line)],
        {:ok, date} <- [Date.from_iso8601(until)],
        Date.compare(date, last) != :gt,
        do: {owner, until}
  end

  defp fold(items) do
    by_anchor = Map.new(items, &{&1.anchor, &1})
    covering = for item <- items, item.covers != [], do: item

    covered =
      for item <- covering,
          anchor <- item.covers,
          Map.has_key?(by_anchor, anchor),
          into: MapSet.new(),
          do: anchor

    for item <- items, not MapSet.member?(covered, item.anchor) do
      case for(anchor <- item.covers, held = by_anchor[anchor], do: held) do
        [] ->
          %{item | covers: []}

        held ->
          type =
            case Enum.uniq(Enum.map(held, & &1.type)) do
              [type] -> type
              _ -> item.type
            end

          due =
            held
            |> Enum.map(& &1.due)
            |> Enum.reject(&is_nil/1)
            |> Enum.concat(List.wrap(item.due))
            |> Enum.min(fn -> nil end)

          %{
            item
            | type: type,
              id: id(type, item.anchor),
              due: due,
              covers: Enum.map(held, & &1.id),
              blast_radius: Enum.min_by([item | held], &radius_rank(&1.blast_radius)).blast_radius
          }
      end
    end
  end

  defp item(type, anchor, fields) do
    Map.merge(
      %{
        id: id(type, anchor),
        type: type,
        anchor: anchor,
        recommendation: nil,
        command: nil,
        due: nil,
        covers: [],
        blast_radius: "coupled",
        branches: []
      },
      Map.new(fields)
    )
  end

  defp radius(word) do
    word = word && String.downcase(word)
    if word in @radii, do: word, else: "coupled"
  end

  defp radius_rank(radius), do: Enum.find_index(@radii, &(&1 == radius)) || 1

  defp id(type, anchor),
    do:
      :crypto.hash(:sha256, type <> "\n" <> anchor)
      |> Base.encode16(case: :lower)
      |> binary_part(0, 8)

  defp recommended(nil), do: nil
  defp recommended(text), do: line(text, ~r/^\s*(?:[-*]\s+)?\**Recommended:\**\s*(.+)$/m)

  defp title(text) do
    (line(text, ~r/^#\s+(.+)$/m) || "an SCR without a title") |> shorten()
  end

  defp line(text, regex) do
    case Regex.run(regex, text) do
      [_, value | _] -> String.trim(value)
      _ -> nil
    end
  end

  defp lines(text, regex), do: for([_, value] <- Regex.scan(regex, text), do: value)

  defp shorten(text) do
    if String.length(text) > 160, do: String.slice(text, 0, 157) <> "...", else: text
  end

  defp wildcard(root, pattern) do
    root
    |> Path.join(pattern)
    |> Path.wildcard()
    |> Enum.map(&Path.relative_to(&1, root))
    |> Enum.sort()
  end

  defp read(root, path) do
    case File.read(Path.join(root, path)) do
      {:ok, text} -> text
      {:error, _} -> nil
    end
  end

  defp ls_files(_root, []), do: []

  defp ls_files(root, specs) do
    case System.cmd("git", ["ls-files", "-z", "--" | specs], cd: root, stderr_to_stdout: true) do
      {listing, 0} -> listing |> String.split(<<0>>, trim: true) |> Enum.sort()
      _ -> []
    end
  end

  @doc "`items` as text grouped by type, or as JSON."
  @spec render([item()], :text | :json) :: String.t()
  def render(items, :json), do: JSON.encode!(%{items: items})

  def render([], :text), do: "no person items"

  def render(items, :text) do
    {asked, unasked} = Enum.split_with(items, & &1.recommendation)

    unasked_group =
      if unasked == [],
        do: [],
        else: [
          "needs a recommendation (#{length(unasked)})\n" <>
            Enum.map_join(unasked, "\n", &render_item/1)
        ]

    asked
    |> Enum.group_by(& &1.type)
    |> Enum.sort_by(fn {type, _} -> Enum.find_index(@types, &(&1 == type)) end)
    |> Enum.map(fn {type, list} ->
      "#{type} (#{length(list)})\n" <> Enum.map_join(list, "\n", &render_item/1)
    end)
    |> then(&Enum.join(unasked_group ++ &1, "\n\n"))
  end

  @doc """
  `items` as one question (`verification/FR-1120`): a line counting the
  items per blast radius and those still needing a recommendation, each
  recommended item numbered, critical first and then by due date, and the
  reply line. An item with no recommendation is counted, not asked.
  """
  @spec question([item()]) :: String.t()
  def question(items) do
    {asked, unasked} = Enum.split_with(items, & &1.recommendation)

    asked =
      Enum.sort_by(
        asked,
        &{radius_rank(&1.blast_radius), &1.due || "~",
         Enum.find_index(@types, fn t -> t == &1.type end), &1.anchor}
      )

    counts = Enum.frequencies_by(asked, & &1.blast_radius)

    head =
      "#{length(asked)} #{if length(asked) == 1, do: "decision", else: "decisions"}: " <>
        Enum.map_join(@radii, ", ", &"#{Map.get(counts, &1, 0)} #{&1}") <>
        case length(unasked) do
          0 -> ""
          1 -> "; 1 needs a recommendation first"
          n -> "; #{n} need a recommendation first"
        end

    numbered =
      for {item, n} <- Enum.with_index(asked, 1),
          do:
            "#{n}. [#{item.blast_radius}] #{item.reason} - recommended: #{item.recommendation} (#{item.id})"

    Enum.join([head | numbered] ++ if(asked == [], do: [], else: [@reply]), "\n")
  end

  defp branches(names) when length(names) > 4,
    do: "#{names |> Enum.take(3) |> Enum.join(", ")} and #{length(names) - 3} more"

  defp branches(names), do: Enum.join(names, ", ")

  defp render_item(item) do
    [
      "  #{item.id}  [#{item.blast_radius}] #{item.anchor}",
      item.recommendation && "    recommended: #{item.recommendation}",
      "    why: #{item.reason}",
      item.due && "    due: #{item.due}",
      item.covers != [] && "    covers: #{Enum.join(item.covers, ", ")}",
      Map.get(item, :branches, []) != [] && "    on: #{branches(item.branches)}",
      Map.get(item, :note) && "    note: #{item.note}",
      "    run: #{item.command || "none in this repository; tick the task when done"}"
    ]
    |> Enum.filter(&is_binary/1)
    |> Enum.join("\n")
  end
end
