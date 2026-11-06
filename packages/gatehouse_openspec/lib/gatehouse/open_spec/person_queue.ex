defmodule Gatehouse.OpenSpec.PersonQueue do
  @moduledoc """
  The decisions that belong to the person, derived from the repository
  (`verification/FR-1065` to `verification/FR-1068`): drafts the
  orchestrator may not approve, open SCRs, unticked attended tasks, patches
  waiting for a protected path, namespaces cited with no requirements, and
  debt rows ending within the window.

  Each item is `%{id, type, anchor, reason, recommendation, command, due,
  covers}`. The id is a hash of the type and the anchor, so it holds while
  the anchor stays. An SCR or patch with `Covers: <anchor>` lines absorbs
  the items at those anchors: it is listed once, under their type when they
  share one, and names their ids in `covers`.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.{CitedIds, Escalation, Metadata, Tree}

  @types ~w(approve scr protected-edit external-action ownership deadline)
  @protected ~r{\.gatehouse\.exs|\.githooks/|openspec/specs/|(?<!proposed/)contract\.yaml|principles\.md|openspec/config\.yaml}
  @task ~r/^- \[([ xX])\]\s+(\d+(?:\.\d+)*)\s+(.*)$/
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
          covers: [String.t()]
        }

  @doc """
  The open person items under `root`. `today:` (`Date.utc_today/0`) and
  `within:` (90 days) bound the debt rows that count as a deadline.
  """
  @spec items(Path.t(), keyword()) :: [item()]
  def items(root, opts \\ []) do
    settings = Gatehouse.OpenSpec.settings(root)
    tree = Tree.load(root, settings)
    today = Keyword.get_lazy(opts, :today, &Date.utc_today/0)
    last = Date.add(today, Keyword.get(opts, :within, 90))
    changes = Tree.changes_dir(settings[:root])

    scrs = scrs(root, changes)
    patches = patches(root, changes)
    named = Enum.map(scrs ++ patches, &Path.basename(&1.anchor))

    (approvals(root, settings, tree) ++
       scrs ++
       patches ++
       tasks(tree, named) ++ ownership(root, settings) ++ deadlines(root, last))
    |> fold()
    |> Enum.sort_by(
      &{Enum.find_index(@types, fn t -> t == &1.type end), &1.due || "~", &1.anchor}
    )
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
        command: "mix gatehouse.openspec.approve #{change.id} --commit"
      )
    end
  end

  defp scrs(root, changes) do
    for path <- wildcard(root, Path.join(changes, "*/scr/*.md")),
        text = read(root, path),
        not Regex.match?(@decided, text) do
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
        covers: lines(text, ~r/^Covers:\s*(\S+)/m)
      )
    end
  end

  defp patches(root, changes) do
    for pattern <- ["*/*.{patch,diff}", "*/patches/*.{patch,diff}"],
        path <- wildcard(root, Path.join(changes, pattern)),
        not applied?(root, path) do
      text = read(root, path)
      targets = lines(text, ~r/^\+\+\+ b\/(\S+)/m) |> Enum.uniq() |> Enum.join(", ")

      item("protected-edit", path,
        reason: "a patch to #{targets} waits for a person",
        recommendation: recommended(text),
        command: "git apply #{path}",
        covers: lines(text, ~r/^Covers:\s*(\S+)/m)
      )
    end
  end

  defp applied?(root, path) do
    match?(
      {_, 0},
      System.cmd("git", ~w(apply --reverse --check) ++ [path], cd: root, stderr_to_stdout: true)
    )
  end

  defp tasks(tree, named) do
    for change <- tree.changes,
        change.tasks,
        {number, text, notes, attended?} <- open_tasks(change.tasks),
        attended? or Regex.match?(@attended, text),
        not Enum.any?(named, &String.contains?(text, &1)) do
      item(
        if(Regex.match?(@protected, text), do: "protected-edit", else: "external-action"),
        "#{change.tasks_path}##{number}",
        reason: shorten(text),
        recommendation: Enum.find_value(notes, &recommended/1),
        command: Enum.find_value(notes, &line(&1, ~r/^Command:\s*`?([^`]+)`?/))
      )
    end
  end

  # Each unticked task as {number, text, its indented lines, under an attended heading?}.
  defp open_tasks(body) do
    {tasks, _heading} =
      body
      |> String.split("\n")
      |> Enum.reduce({[], false}, fn raw, {acc, heading} ->
        case {Regex.run(@task, raw), acc} do
          {[_, box, number, text], _} ->
            {[{box == " ", number, text, [], heading} | acc], heading}

          {nil, [{open?, n, t, notes, a} | rest]}
          when binary_part(raw, 0, min(byte_size(raw), 2)) == "  " ->
            {[{open?, n, t, [String.trim(raw) | notes], a} | rest], heading}

          {nil, _} ->
            if String.starts_with?(raw, "#"),
              do: {acc, raw =~ ~r/\(attended\)/i},
              else: {acc, heading}
        end
      end)

    for {true, n, t, notes, a} <- Enum.reverse(tasks), do: {n, t, Enum.reverse(notes), a}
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
              covers: Enum.map(held, & &1.id)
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
        covers: []
      },
      Map.new(fields)
    )
  end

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

    {render(items, Keyword.get(opts, :format, :text)), recorded}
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

  @doc "`items` as text grouped by type, or as JSON."
  @spec render([item()], :text | :json) :: String.t()
  def render(items, :json), do: JSON.encode!(%{items: items})

  def render([], :text), do: "no person items"

  def render(items, :text) do
    items
    |> Enum.group_by(& &1.type)
    |> Enum.sort_by(fn {type, _} -> Enum.find_index(@types, &(&1 == type)) end)
    |> Enum.map_join("\n\n", fn {type, list} ->
      "#{type} (#{length(list)})\n" <> Enum.map_join(list, "\n", &render_item/1)
    end)
  end

  defp render_item(item) do
    [
      "  #{item.id}  #{item.anchor}",
      item.recommendation && "    recommended: #{item.recommendation}",
      "    why: #{item.reason}",
      item.due && "    due: #{item.due}",
      item.covers != [] && "    covers: #{Enum.join(item.covers, ", ")}",
      "    run: #{item.command || "none in this repository; tick the task when done"}"
    ]
    |> Enum.filter(&is_binary/1)
    |> Enum.join("\n")
  end
end
