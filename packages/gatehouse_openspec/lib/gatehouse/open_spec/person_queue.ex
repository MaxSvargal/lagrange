defmodule Gatehouse.OpenSpec.PersonQueue do
  @moduledoc """
  The decisions that belong to the person, derived from the repository
  (`verification/FR-1065` to `verification/FR-1068`): drafts the
  orchestrator may not approve, open SCRs, unticked attended tasks or tasks
  carrying one of the product's `person_markers` (those
  needing the signed-in agent CLI listed together as `machine` items,
  `verification/FR-1110`), patches waiting for a protected path, person
  files not yet done
  (`verification/FR-1118`), namespaces cited with no requirements, and
  debt rows ending within the window. A person file takes its reason from
  the task whose `{person: person/<file>}` marker names it, ticked or not.

  Each item is `%{id, type, anchor, reason, recommendation, command, due,
  covers, blast_radius, branches}` (`verification/FR-1120`): the radius is
  a person file's `Blast-radius:`, an SCR's `## Blast radius` first word,
  or the change's `blast_radius:` for an approval or a task, and `coupled`
  when the source names none. The id hashes the type and the anchor. An
  item with `Covers: <anchor>` lines absorbs the items at those anchors and
  names their ids in `covers`. `PersonQueue.Render` prints the items.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.{CitedIds, Escalation, Metadata, PersonFiles, ScrStatus, Tasks, Tree}

  @types ~w(approve machine scr protected-edit external-action ownership deadline)
  @radii ~w(critical coupled contained)
  @protected ~r{\.gatehouse\.exs|\.githooks/|openspec/specs/|(?<!proposed/)contract\.yaml|principles\.md|openspec/config\.yaml}
  @attended ~r/^(\(attended|attended\b|\{person:)/i
  @machine_text ["mix test.live", "LAGRANGE_INTEGRATION_CLI"]
  @machine_command "mix lagrange.loop doctor"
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
      &{type_rank(&1.type), &1.due || "~", &1.anchor}
    )
  end

  defp change_items(root, settings, applied?) do
    tree = Tree.load(root, settings)
    changes = Tree.changes_dir(settings[:root])
    scrs = scrs(root, changes, settings[:scr_statuses] || %{})
    patches = patches(root, changes, applied?)
    named = Enum.map(scrs ++ patches, &Path.basename(&1.anchor))

    approvals(root, settings, tree) ++
      scrs ++
      patches ++
      person_files(root, tree, applied?) ++ tasks(tree, named, settings[:person_markers] || [])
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
            do: "mix gatehouse.needs_person --accept #{path}",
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

      item("protected-edit", path,
        reason: person_reason(:patch, text),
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

  defp tasks(tree, named, markers) do
    for change <- tree.changes,
        change.tasks,
        task <- PersonFiles.tasks(change.tasks),
        not task.ticked?,
        %{number: number, text: text, notes: notes} = task,
        machine?(task) or attended?(task) or marked?(task, markers),
        PersonFiles.marked(task) |> Enum.filter(&String.starts_with?(&1, "person/")) == [],
        not Enum.any?(named, &String.contains?(text, &1)) do
      {type, reason, command} =
        cond do
          machine?(task) ->
            {"machine", "#{change.id} #{number}: #{strip_marker(text)}", @machine_command}

          Regex.match?(@protected, text) ->
            {"protected-edit", text, nil}

          true ->
            {"external-action", text, nil}
        end

      item(type, "#{change.tasks_path}##{number}",
        reason: shorten(reason),
        recommendation: Enum.find_value(notes, &recommended/1),
        command: command || Enum.find_value(notes, &line(&1, ~r/^Command:\s*`?([^`]+)`?/)),
        blast_radius: radius(Metadata.text(change.metadata, "blast_radius"))
      )
    end
  end

  @doc """
  The numbers of `change`'s unticked tasks under `root` that need a person
  at a machine with the signed-in agent CLI (`verification/FR-1110`,
  `coding-loop/FR-148`): marked `{person: machine}`, or attended and
  running `mix test.live` or setting `LAGRANGE_INTEGRATION_CLI`.
  """
  @spec machine(Path.t(), String.t()) :: [String.t()]
  def machine(root, change) do
    dir = Tree.changes_dir(Gatehouse.OpenSpec.settings(root)[:root])

    case File.read(Path.join([root, dir, change, "tasks.md"])) do
      {:ok, body} ->
        for task <- PersonFiles.tasks(body), not task.ticked?, machine?(task), do: task.number

      {:error, _} ->
        []
    end
  end

  defp machine?(task) do
    "machine" in PersonFiles.marked(task) or
      ((attended?(task) or String.contains?(task.text, "(attended")) and
         String.contains?(task.text, @machine_text))
  end

  # `verification/FR-10471`: a product marker (`coding-loop/FR-891`) the loop skips is listed here.
  defp marked?(task, markers),
    do:
      Enum.any?(markers, fn m -> Enum.any?([task.text | task.notes], &String.contains?(&1, m)) end)

  defp attended?(task) do
    Regex.match?(@attended, task.text) or Tasks.person?(task) or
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

    covered =
      for item <- items,
          anchor <- item.covers,
          Map.has_key?(by_anchor, anchor),
          into: MapSet.new(),
          do: anchor

    for item <- items, not MapSet.member?(covered, item.anchor) do
      case for(anchor <- item.covers, held = by_anchor[anchor], do: held) do
        [] -> %{item | covers: []}
        held -> absorb(item, held)
      end
    end
  end

  defp absorb(item, held) do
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

  @doc "The blast radii, most severe first."
  @spec radii() :: [String.t()]
  def radii, do: @radii

  @doc "The place of `radius` in `radii/0`, `coupled` for an unknown one."
  @spec radius_rank(String.t()) :: non_neg_integer()
  def radius_rank(radius), do: Enum.find_index(@radii, &(&1 == radius)) || 1

  @doc "The place of `type` in the listing order of the item types."
  @spec type_rank(String.t()) :: non_neg_integer() | nil
  def type_rank(type), do: Enum.find_index(@types, &(&1 == type))

  defp id(type, anchor),
    do:
      :crypto.hash(:sha256, type <> "\n" <> anchor)
      |> Base.encode16(case: :lower)
      |> binary_part(0, 8)

  defp recommended(nil), do: nil
  defp recommended(text), do: line(text, ~r/^\s*(?:[-*]\s+)?\**Recommended:\**\s*(.+)$/m)

  defp title(text), do: shorten(line(text, ~r/^#\s+(.+)$/m) || "an SCR without a title")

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

  @doc """
  One run of the queue at `root`: its items rendered in `format:`
  (`:text`), and, unless `within:` (days) names a window of its own, the
  result of `record/3`.
  """
  @spec run(Path.t(), keyword()) :: {String.t(), {:ok, map()} | {:error, String.t()}}
  def run(root, opts \\ []) do
    items = items(root, Keyword.take(opts, [:today]) ++ [within: opts[:within] || 90])

    recorded =
      if opts[:within],
        do: {:ok, %{opened: 0, closed: 0}},
        else: record(root, items, Keyword.take(opts, [:test]))

    {Gatehouse.OpenSpec.PersonQueue.Render.render(items, Keyword.get(opts, :format, :text)),
     recorded}
  end

  @doc """
  Appends a `person_item` event for each change since the last run
  (`coding-loop/FR-169`): `opened` for an item of `items` not recorded
  open, `closed` for one recorded open that `items` no longer holds.
  `test:` overrides the test mark, and events are read under the same
  mark. Returns the counts, or the first append error.
  """
  @spec record(Path.t(), [item()], keyword()) ::
          {:ok, %{opened: non_neg_integer(), closed: non_neg_integer()}} | {:error, String.t()}
  def record(root, items, opts \\ []) do
    test? = Keyword.get_lazy(opts, :test, &Gatehouse.Events.test_run?/0)

    open =
      for %{"data" => %{"item" => id} = data} <-
            Gatehouse.Events.read(root, with_test: test?, kind: "person_item"),
          reduce: %{} do
        acc -> if data["state"] == "opened", do: Map.put(acc, id, data), else: Map.delete(acc, id)
      end

    listed = MapSet.new(items, & &1.id)

    changes =
      for(item <- items, not Map.has_key?(open, item.id), do: {item.id, item.type, :opened}) ++
        for {id, data} <- Enum.sort(open),
            not MapSet.member?(listed, id),
            do: {id, data["type"], :closed}

    Enum.reduce_while(changes, {:ok, %{opened: 0, closed: 0}}, fn {id, type, state}, {:ok, n} ->
      data = %{"item" => id, "type" => type, "state" => Atom.to_string(state)}

      case Gatehouse.Events.append(root, "person_item", data, source: "person_queue", test: test?) do
        :ok -> {:cont, {:ok, Map.update!(n, state, &(&1 + 1))}}
        error -> {:halt, error}
      end
    end)
  end
end
