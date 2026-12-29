defmodule Lagrange.Loop.Orchestrator do
  @moduledoc """
  The orchestrator's ledger and brief (`coding-loop/FR-196`): `put/5`,
  `done/4` and `list/2` over `Lagrange.Loop.Store.LedgerEntry`, each write
  under the person, surface and session that made it (`coding-loop/FR-197`),
  `act/4` and `acts/2`, the record of every other act under the same three,
  `client/1`, which refuses a coder and the runner, and `brief/2`, the one
  picture every client reads.
  """
  @moduledoc tier: :internal

  require Ash.Query
  import Ash.Expr, only: [expr: 1]

  alias Lagrange.Loop.{Bounded, Config, Decide, Decision, Git, Inbox, Runtime, Steer}
  alias Lagrange.Loop.Store.{Event, Hold, Item, LedgerEntry, LedgerRule, Loop, TaskRun}

  @decisions 10
  @whole "mix lagrange.loop status and mix lagrange.loop inbox"
  @expired "hold-expired"
  @examples 3

  @doc "The person acting: `LAGRANGE_PERSON` when set, else the Unix account."
  @spec person() :: String.t()
  def person do
    Enum.find_value(["LAGRANGE_PERSON", "USER", "LOGNAME"], "unknown", fn var ->
      case Lagrange.Env.get(var) do
        value when value not in [nil, ""] -> value
        _ -> nil
      end
    end)
  end

  @doc """
  Writes the `kind` entry `key` of `root` with `text`: a new key at rev 0
  in its kind's first state, a known one with its state, text and data
  replaced and its rev raised. Options: `:state`, `:data`, `:person`,
  `:surface` (default `cli`), `:session` (default `LAGRANGE_SESSION_ID`),
  and `:rev`, the entry's `rev` the command read (`coding-loop/FR-207`):
  on a known key it applies only at that `rev`, else it is refused as
  `stale` with the entry's state. A command from the MCP server or with
  `by: :orchestrator` must carry it on a known key; `rev: :current` acts
  on the current one. `:at` writes a new entry at that time, for an
  imported decision whose data is kept as its source gave it. A new
  entry's data also holds `change`, `task`, `requirement` and `actor` of
  `Gatehouse.Events.context/2` (`coding-loop/FR-706`), nil when unknown;
  `:env` overrides the environment read.
  """
  @spec put(Path.t(), String.t(), String.t(), String.t(), keyword()) ::
          {:ok, struct()} | {:error, String.t()}
  def put(root, kind, key, text, opts \\ []) do
    with :ok <- client("ledger put"),
         :ok <- known_rev(root, kind, key, opts),
         :ok <- decision_data(root, kind, key, opts),
         do: write(root, kind, key, text, opts)
  end

  defp decision_data(root, "decision", key, opts) do
    if opts[:at] || entry(root, "decision", key),
      do: :ok,
      else: Decision.validate(Keyword.get(opts, :data, %{}))
  end

  defp decision_data(_root, _kind, _key, _opts), do: :ok

  defp known_rev(root, kind, key, opts) do
    if entry(root, kind, key), do: Steer.required("ledger put #{kind} #{key}", opts), else: :ok
  end

  defp write(root, kind, key, text, opts) do
    by = by(opts)

    result =
      case entry(root, kind, key) do
        nil ->
          state =
            Keyword.get_lazy(opts, :state, fn -> List.first(LedgerRule.states()[kind] || []) end)

          attrs =
            Map.merge(by, %{
              repo_root: root,
              kind: kind,
              key: key,
              state: state,
              text: text,
              data: Map.merge(identity(root, opts), Keyword.get(opts, :data, %{}))
            })

          {action, attrs} =
            if at = opts[:at], do: {:import, Map.put(attrs, :at, at)}, else: {:write, attrs}

          LedgerEntry |> Ash.Changeset.for_create(action, attrs) |> Ash.create()

        entry ->
          attrs =
            by
            |> Map.put(:text, text)
            |> Map.put(:state, Keyword.get(opts, :state, entry.state))
            |> Map.put(:data, revised(entry.data, opts))

          revise(root, entry, attrs, by, opts[:rev])
      end

    if Keyword.get(opts, :event, true),
      do: recorded(root, result, by, "put"),
      else: recorded(nil, result, by, "put")
  end

  @identity ~w(change task requirement actor)

  defp identity(root, opts) do
    root
    |> Gatehouse.Events.context(Keyword.get_lazy(opts, :env, &System.get_env/0))
    |> Map.take(@identity)
  end

  defp revised(data, opts) do
    case Keyword.fetch(opts, :data) do
      {:ok, new} -> Map.merge(Map.take(data, @identity), new)
      :error -> data
    end
  end

  defp revise(_root, entry, attrs, _by, rev) when not is_integer(rev),
    do: entry |> Ash.Changeset.for_update(:revise, attrs) |> Ash.update()

  defp revise(root, entry, attrs, by, read) do
    entry
    |> Ash.Changeset.for_update(:revise, attrs)
    |> Ash.Changeset.filter(expr(rev == ^read))
    |> Ash.update()
    |> case do
      {:ok, entry} ->
        {:ok, entry}

      {:error, error} ->
        if Steer.stale?(error), do: stale(root, entry, attrs, by, read), else: {:error, error}
    end
  end

  defp stale(root, entry, attrs, by, read) do
    fresh = Ash.get!(LedgerEntry, entry.id)

    same =
      Map.take(fresh, [:text, :state, :data, :person]) ==
        Map.take(attrs, [:text, :state, :data, :person])

    if read == fresh.rev - 1 and same do
      {:ok, fresh}
    else
      subject = "#{fresh.kind} #{fresh.key}"
      Steer.record_stale(root, subject, by, read, fresh.rev)
      {:error, Steer.stale_text(subject, fresh.rev, fresh.text, fresh.person, fresh.updated_at)}
    end
  end

  @doc "Moves the `kind` entry `key` of `root` to its kind's closing state, with the options of `put/5`."
  @spec done(Path.t(), String.t(), String.t(), keyword()) ::
          {:ok, struct()} | {:error, String.t()}
  def done(root, kind, key, opts \\ []) do
    closing = %{"lane" => "landed", "merge" => "landed", "plan" => "done", "directive" => "done"}

    with :ok <- client("ledger done") do
      case entry(root, kind, key) do
        nil ->
          {:error, "no #{kind} entry #{key} in the ledger"}

        entry ->
          state = Map.get(closing, kind)
          write(root, kind, key, entry.text, Keyword.merge(opts, state: state, data: entry.data))
      end
    end
  end

  @doc """
  Writes the loop's own entry `kind` `key` of `root` once, under the person
  and surface `watch`, at `:at` with `:data` (`coding-loop/FR-2039`), with
  no `ledger` event, so no presence; a key already written is returned as it is.
  """
  @spec append(Path.t(), String.t(), String.t(), String.t(), keyword()) ::
          {:ok, struct()} | {:error, String.t()}
  def append(root, kind, key, text, opts \\ []) do
    case entry(root, kind, key) do
      nil ->
        write(
          root,
          kind,
          key,
          text,
          Keyword.merge([person: "watch", surface: "watch", session: nil, event: false], opts)
        )

      entry ->
        {:ok, entry}
    end
  end

  @doc """
  `:ok` when the caller may act as an orchestrator client: a coder
  (`GATEHOUSE_ACTOR=agent`) or the runner (`runner`) may not write the
  ledger or hand off, so `command` is refused for them.
  """
  @spec client(String.t()) :: :ok | {:error, String.t()}
  def client(command) do
    case Gatehouse.Actor.parse(Lagrange.Env.get("GATEHOUSE_ACTOR")) do
      :person ->
        :ok

      actor ->
        {:error,
         "GATEHOUSE_ACTOR is #{actor}: a coder or the runner is not an orchestrator client, so #{command} is refused"}
    end
  end

  @doc """
  Records the act `command` on `subject` in `root` under the person,
  surface and session of `opts`, as `put/5` takes them, and its `:actor`,
  `person` (the default) or `orchestrator` (`coding-loop/FR-009`): one
  `act` event.
  """
  @spec act(Path.t(), String.t(), String.t(), keyword()) :: :ok
  def act(root, command, subject, opts \\ []) do
    by = by(opts)

    Ash.create!(
      Event,
      %{
        repo_root: root,
        kind: "act",
        data: %{
          "command" => command,
          "subject" => subject,
          "person" => by.person,
          "surface" => by.surface,
          "session" => by.session,
          "actor" => Keyword.get(opts, :actor, "person")
        }
      },
      action: :record
    )

    :ok
  end

  @doc "The acts and ledger writes of `person` in `root`, oldest first, one line each."
  @spec acts(Path.t(), String.t()) :: [String.t()]
  def acts(root, person) do
    Event
    |> Ash.Query.filter(repo_root == ^root and kind in ["act", "ledger"])
    |> Ash.Query.filter(data[:person] == ^person)
    |> Ash.Query.sort(inserted_at: :asc, seq: :asc)
    |> Ash.read!()
    |> Enum.map(fn event ->
      d = event.data
      session = if s = d["session"], do: " session #{s}", else: ""

      what =
        if event.kind == "act",
          do: String.trim("#{d["command"]} #{d["subject"]}") <> actor(d["actor"]),
          else: "ledger #{d["act"]} #{d["entry"]} rev #{d["rev"]}"

      "#{at(event.inserted_at)} #{d["person"]} #{d["surface"]}#{session}: #{what}"
    end)
  end

  defp actor(nil), do: ""
  defp actor(actor), do: ", actor #{actor}"

  @doc """
  The orchestrator's `decision` entries of `root` from the last `days`
  days before `now`, grouped by shape (`coding-loop/FR-702`): the command
  (`command` of the data, else the first word of `what`), the subject
  kind (the key up to its first `:`) and the reason's class (`class`,
  else `unclassified`); each with its count and keys, the largest first.
  """
  @spec repeats(Path.t(), pos_integer(), DateTime.t()) :: [map()]
  def repeats(root, days, now \\ DateTime.utc_now()) do
    since = DateTime.add(now, -days * 86_400, :second)

    for entry <- list(root, kind: "decision"),
        data = entry.data || %{},
        data["actor"] == "orchestrator",
        DateTime.compare(entry.inserted_at, since) != :lt do
      {shape(entry.key, data), entry.key}
    end
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.map(fn {{command, subject, class}, keys} ->
      %{command: command, subject: subject, class: class, count: length(keys), keys: keys}
    end)
    |> Enum.sort_by(&{-&1.count, &1.command, &1.subject, &1.class})
  end

  defp shape(key, data) do
    command = data["command"] || (data["what"] || "") |> String.split(" ", parts: 2) |> hd()
    subject = key |> String.split(":", parts: 2) |> hd()
    {command, subject, data["class"] || "unclassified"}
  end

  @doc "The ledger of `root`, or of every repository when nil, oldest first, narrowed by `:kind` and `:person`."
  @spec list(Path.t() | nil, keyword()) :: [struct()]
  def list(root, opts \\ []) do
    query =
      if root,
        do: Ash.Query.for_read(LedgerEntry, :in_repo, %{repo_root: root}),
        else:
          LedgerEntry
          |> Ash.Query.for_read(:read)
          |> Ash.Query.sort(inserted_at: :asc, kind: :asc, key: :asc)

    query = if k = opts[:kind], do: Ash.Query.filter(query, kind == ^k), else: query
    query = if p = opts[:person], do: Ash.Query.filter(query, person == ^p), else: query
    Ash.read!(query)
  end

  @doc "One ledger entry as a line: kind, key, state, rev, person and text."
  @spec line(struct()) :: String.t()
  def line(entry) do
    state = if entry.state, do: " #{entry.state}", else: ""

    "#{entry.kind} #{entry.key}#{state} rev #{entry.rev} by #{entry.person}: #{entry.text}" <>
      if(entry.kind == "decision", do: Decision.fields(entry.data || %{}), else: "")
  end

  @doc """
  The brief of `root` (`coding-loop/FR-196`): `%{body:, hash:, presence:,
  attended:, text:}`. `body` is a pure function of the loop database and the base
  ref, capped at `loop: [orchestrator: [brief_bytes:]]`; `hash` is its
  `state-hash:`; `presence` names who acted within `presence_minutes` and
  `attended` whether the person acted within one vitals window
  (`coding-loop/FR-2040`), both outside the hash; `text` is the first three as printed. Options:
  `:base` (default the gatehouse base), `:now` (the presence line's clock,
  default the current time), `:person` (default `person/0`).
  """
  @spec brief(Path.t(), keyword()) :: %{
          body: String.t(),
          hash: String.t(),
          presence: String.t(),
          attended: String.t(),
          text: String.t()
        }
  def brief(root, opts \\ []) do
    base = opts[:base] || Gatehouse.Base.ref(root)
    sha = Git.commit(root, base) || ""
    config = base_config(root, sha)
    settings = config[:orchestrator]

    sections = [
      critical(root),
      vitals(root),
      part("loops", loops(root), "mix lagrange.loop status"),
      part("lanes", open_entries(root, "lane"), "mix lagrange.loop ledger list --kind lane"),
      part(
        "merge queue",
        open_entries(root, "merge"),
        "mix lagrange.loop ledger list --kind merge"
      ),
      waiting(root, opts[:now] || DateTime.utc_now()),
      approved(root, base),
      part("notices", notices(root), "mix lagrange.loop inbox"),
      part("holds and budget", holds(root), "mix lagrange.loop status", [
        budget(config),
        Lagrange.Loop.Tokens.brief_line(opts[:now] || DateTime.utc_now())
      ]),
      plan(root, opts),
      decisions(root),
      part("writers", writers(root, opts[:now] || DateTime.utc_now()), nil)
    ]

    sections = Enum.reject(sections, &is_nil/1)
    body = capped(header(root, base, sha, config), sections, settings[:brief_bytes])
    hash = hash(body)
    now = opts[:now] || DateTime.utc_now()
    presence = presence(root, now, settings[:presence_minutes])
    minutes = (config[:vitals] || [])[:minutes]

    attended =
      Lagrange.Loop.Attended.line(Lagrange.Loop.Attended.state(root, now: now, minutes: minutes))

    %{
      body: body,
      hash: hash,
      presence: presence,
      attended: attended,
      text: body <> "state-hash: #{hash}\n" <> presence <> "\n"
    }
  end

  defp plan(root, opts) do
    rows = Lagrange.Loop.PlanItems.brief_lines(root, opts[:now] || DateTime.utc_now())

    "plan"
    |> part(rows, nil, Lagrange.Loop.Window.brief_lines(opts[:person] || person()))
    |> grouped([group(rows, "plan", "mix lagrange.loop ledger list --kind plan")])
  end

  # `coding-loop/FR-1899`: each person and surface that wrote the ledger, with
  # the age of its last write (its newest `updated_at`, so an old entry edited
  # an hour ago counts as an hour-old write); past 24 hours it is history, not
  # a peer that is still writing. Oldest last write first.
  @live_writer_seconds 24 * 60 * 60
  defp writers(root, now) do
    LedgerEntry
    |> Ash.Query.filter(repo_root == ^root)
    |> Ash.Query.distinct([:person, :surface])
    |> Ash.Query.sort(person: :asc, surface: :asc, updated_at: :desc)
    |> Ash.read!()
    |> Enum.map(&{&1.updated_at, &1.person, &1.surface})
    |> Enum.sort_by(fn {last, person, surface} ->
      {DateTime.to_unix(last, :microsecond), person, surface}
    end)
    |> Enum.map(fn {last, person, surface} ->
      label =
        if DateTime.diff(now, last) > @live_writer_seconds,
          do: " - history, not a live peer",
          else: ""

      "#{person} (#{surface}): last write #{Lagrange.Loop.HoldLift.age(last, now)} ago#{label}"
    end)
  end

  # A section: its title, its rows oldest first, the command that lists
  # them all (`nil`: its rows are grouped, not dropped), how many rows are
  # left out, and the fixed lines after the rows.
  defp part(title, rows, more, tail \\ []),
    do: %{title: title, rows: rows, more: more, hidden: 0, tail: tail}

  # Groups of items that wait: each prints its newest rows and counts the others.
  defp waits(title, groups, tail) do
    title
    |> part(Bounded.rows(groups, Bounded.bytes(), @whole), nil, tail)
    |> grouped(groups)
  end

  # A section over the cap prints `groups` instead of its rows.
  defp grouped(section, groups), do: Map.put(section, :groups, groups)

  defp group(rows, label, command), do: %{rows: rows, more: " #{label}: #{command}"}

  # One expired hold stands for all: each waits on a person's word and stops nothing.
  defp group(rows, class, label, command) do
    rows
    |> group(label, command)
    |> Map.put(:most, if(class == @expired, do: 1, else: @examples))
  end

  # The open critical items before every other part, the expired holds last.
  defp critical(root) do
    case for(i <- Inbox.items(root), i.severity == "critical", do: i)
         |> Enum.sort_by(&expired_hold?/1) do
      [] ->
        nil

      items ->
        groups =
          for {class, rows} <- grouped_by(items, &class/1) do
            rows
            |> Enum.map(&critical_line/1)
            |> Enum.reverse()
            |> group(class, class, "mix lagrange.loop inbox --critical")
          end

        waits("critical", groups, ["mix lagrange.loop inbox --for orchestrator --critical"])
    end
  end

  defp critical_line(item), do: "#{item.key}: #{item.reason}"
  defp class(item), do: (item.key || "") |> String.split(":", parts: 2) |> hd()
  defp expired_hold?(item), do: class(item) == @expired

  # The rows by `fun`, the groups in the order of their first row.
  defp grouped_by(rows, fun) do
    grouped = Enum.group_by(rows, fun)
    rows |> Enum.map(fun) |> Enum.uniq() |> Enum.map(&{&1, grouped[&1]})
  end

  # The open stall items, then `coding-loop/FR-2039`'s newest vitals entry not
  # acted on, before every other part.
  defp vitals(root) do
    stalls =
      for i <- Inbox.items(root), String.starts_with?(i.key || "", "stall:"), do: i.reason

    case {stalls, Lagrange.Loop.Vitals.unacted(root)} do
      {[], nil} ->
        nil

      {stalls, nil} ->
        part("vitals", stalls, nil)

      {stalls, entry} ->
        part("vitals", stalls ++ ["#{entry.key}: #{entry.text}"], nil, [
          "act on it, then: mix lagrange.loop vitals acted #{entry.key} --started LIST --drafted LIST"
        ])
    end
  end

  # The changes the base holds approved in the watch's start order with
  # their waiting counts (`coding-loop/FR-492`), then those only the checkout
  # holds (`coding-loop/FR-731`); over the cap the last ones go first.
  defp approved(root, base) do
    {lines, here} = Lagrange.Loop.Watch.approved_on_base(root, base)

    "approved"
    |> part(lines, "mix lagrange.loop status", here)
    |> Map.put(:drop, :last)
  end

  # The body within `cap`: the sections that wait on someone are grouped into
  # their share of it, then the others drop their oldest rows.
  defp capped(header, sections, cap) do
    if byte_size(render(header, sections)) <= cap,
      do: render(header, sections),
      else: header |> share(sections, cap) |> then(&dropped(header, &1, cap))
  end

  # Half of what the titles, counts and fixed lines leave, or more when the
  # droppable rows need less; a section under its even share stays whole, and
  # the names of a group come before any row.
  defp share(header, sections, cap) do
    bare = Enum.map(sections, &%{&1 | rows: [], hidden: length(&1.rows) + &1.hidden})
    room = cap - byte_size(render(header, bare))
    {kept, droppable} = Enum.split_with(sections, &is_nil(&1.more))
    named = kept |> Enum.sum_by(&named/1) |> min(room)
    room = max(max(div(room, 2), room - Enum.sum_by(droppable, &size/1)) - named, 0)

    shares =
      kept
      |> Enum.sort_by(&size/1)
      |> Enum.reduce({%{}, room, length(kept)}, fn section, {shares, room, n} ->
        own = min(named(section), named)
        share = min(size(section) - own, div(room, n))
        {Map.put(shares, section.title, own + share), room - share, n - 1}
      end)
      |> elem(0)

    Enum.map(sections, fn section ->
      if is_nil(section.more) and shares[section.title] < size(section),
        do: %{section | rows: Bounded.rows(groups(section), shares[section.title], @whole)},
        else: section
    end)
  end

  defp groups(%{groups: groups}), do: groups
  defp groups(section), do: [group(section.rows, section.title, @whole)]

  defp named(section) do
    for %{names: names} = group <- groups(section), reduce: 0 do
      sum -> sum + Enum.sum_by(names, &(byte_size(&1) + 1)) + byte_size(group.more) + 20
    end
  end

  defp size(section), do: Enum.sum_by(section.rows, &(byte_size(&1) + 3))

  defp dropped(header, sections, cap) do
    body = render(header, sections)

    case byte_size(body) <= cap || victim(sections) do
      true -> body
      nil -> cut(body, cap)
      index -> dropped(header, List.update_at(sections, index, &drop_oldest/1), cap)
    end
  end

  # A header or fixed lines longer than the cap leave only a plain cut.
  defp cut(body, cap) do
    line = "\ncut at the cap of #{cap} bytes; the whole: #{@whole}\n"
    kept = body |> binary_part(0, max(cap - byte_size(line), 0)) |> String.replace_invalid("")
    kept <> line
  end

  defp victim(sections) do
    sections
    |> Enum.with_index()
    |> Enum.reduce(nil, fn
      {%{more: more, rows: [_ | _] = rows}, index}, best when is_binary(more) ->
        if best == nil or length(rows) > elem(best, 1), do: {index, length(rows)}, else: best

      _, best ->
        best
    end)
    |> case do
      nil -> nil
      {index, _} -> index
    end
  end

  defp drop_oldest(%{drop: :last, rows: rows} = section),
    do: %{section | rows: Enum.drop(rows, -1), hidden: section.hidden + 1}

  defp drop_oldest(%{rows: [_ | rows]} = section),
    do: %{section | rows: rows, hidden: section.hidden + 1}

  defp render(header, sections), do: Enum.join([header | Enum.map(sections, &section/1)], "\n")

  defp section(%{rows: [], hidden: 0, tail: []} = section), do: "#{section.title}:\n  (none)\n"

  defp section(section) do
    more = if section.hidden > 0, do: ["+#{section.hidden} more: #{section.more}"], else: []

    "#{section.title}:\n" <>
      Enum.map_join(section.rows ++ more ++ section.tail, "", &"  #{&1}\n")
  end

  # The people whose acts the events record within `minutes` before `now`,
  # the latest first, each with the age of their last act.
  defp presence(root, now, minutes) do
    since = DateTime.add(now, -minutes * 60, :second)

    people =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(
        inserted_at >= ^since and inserted_at <= ^now and not is_nil(data[:person])
      )
      |> Ash.Query.sort([inserted_at: :desc], prepend?: true)
      |> Ash.read!()
      |> Enum.group_by(& &1.data["person"])
      |> Enum.map(fn {person, [last | _]} -> {DateTime.diff(now, last.inserted_at), person} end)
      |> Enum.sort()

    case people do
      [] ->
        "present: none within #{minutes}m"

      _ ->
        "present: " <>
          Enum.map_join(people, ", ", fn {age, person} -> "#{person} #{div(age, 60)}m ago" end)
    end
  end

  defp header(root, base, sha, config) do
    settings = settings(config)

    rev = Enum.map_join(Steer.revs(root), ", ", fn {subject, rev} -> "#{subject} #{rev}" end)

    """
    brief of #{Path.basename(root)} on #{base} #{String.slice(sha, 0, 12)}
    settings #{String.slice(hash(settings), 0, 12)}: #{settings}
    rev: #{rev}
    #{Runtime.line(Runtime.last(root))}
    """
  end

  defp settings(config) do
    models =
      for role <- [:coder, :reviewer], radius <- [:contained, :coupled, :critical] do
        "#{role} #{radius} #{get_in(config, [:models, role, radius, :model])}"
      end

    Enum.join(
      [
        "plan #{inspect(config[:plan])}",
        "models #{Enum.join(models, ", ")}",
        "session_tokens #{config[:session_tokens]}",
        "batch_tasks #{config[:batch_tasks] || "unset"}",
        "lanes #{inspect(config[:lanes])}",
        "staging #{get_in(config, [:staging, :host]) || "none"}"
      ],
      "; "
    )
  end

  defp loops(root) do
    runs =
      TaskRun
      |> Ash.Query.filter(repo_root == ^root)
      |> Ash.Query.filter(state in [:running, :waiting])
      |> Ash.Query.sort(inserted_at: :asc, id: :asc)
      |> Ash.read!()
      |> Enum.group_by(& &1.loop_id)

    Loop
    |> Ash.Query.filter(repo_root == ^root and is_nil(outcome))
    |> Ash.Query.sort(inserted_at: :asc, id: :asc)
    |> Ash.read!()
    |> Enum.map(fn loop ->
      lines =
        runs
        |> Map.get(loop.id, [])
        |> Enum.map_join(
          "",
          &"\n    run #{short(&1.id)} #{&1.change} #{&1.task}: #{&1.state}"
        )

      "loop #{short(loop.id)} #{loop.kind} #{Enum.join(loop.changes, ", ")} since #{at(loop.inserted_at)}" <>
        lines
    end)
  end

  defp open_entries(root, kind) do
    closed = %{"lane" => ["landed"], "merge" => ["landed"], "plan" => ["done"]}

    root
    |> sorted(kind, closed[kind])
    |> Enum.map(&line/1)
  end

  # The ten latest decisions, oldest first; the rest count as left out.
  defp decisions(root) do
    query =
      LedgerEntry
      |> Ash.Query.filter(repo_root == ^root)
      |> Ash.Query.filter(kind == "decision")

    reversed = query |> Ash.read!() |> Decision.reversed_by()

    rows =
      query
      |> Ash.Query.sort(inserted_at: :desc, key: :desc)
      |> Ash.Query.limit(@decisions)
      |> Ash.read!()
      |> Enum.reverse()
      |> Enum.map(&"#{line(&1)} (at #{at(&1.inserted_at)})#{reversed_mark(reversed, &1.key)}")

    section = part("decisions", rows, "mix lagrange.loop ledger list --kind decision")
    %{section | hidden: Ash.count!(query) - length(rows)}
  end

  defp reversed_mark(reversed, key) do
    case reversed[key] do
      nil -> ""
      by -> " reversed by #{by}"
    end
  end

  # Oldest first by stored time, then key: two entries of one instant keep
  # one order in every run.
  defp sorted(root, kind, closed) do
    LedgerEntry
    |> Ash.Query.filter(repo_root == ^root)
    |> Ash.Query.filter(kind == ^kind and (is_nil(state) or state not in ^closed))
    |> Ash.Query.sort(inserted_at: :asc, key: :asc)
    |> Ash.read!()
  end

  defp waiting(root, now) do
    asks =
      for run <-
            TaskRun
            |> Ash.Query.filter(repo_root == ^root)
            |> Ash.Query.filter(state == :waiting and not is_nil(ask))
            |> Ash.read!(),
          do: %{
            time: run.inserted_at,
            id: run.id,
            name: short(run.id),
            to: Decide.addressee(root, run),
            text:
              "#{Decide.addressee(root, run)} ask #{run.change} #{run.task} since #{at(run.inserted_at)} (#{short(run.id)}): #{run.ask} (mix lagrange.loop log #{short(run.loop_id)})",
            kind: "ask",
            group: "ask",
            class: nil,
            critical: false
          }

    items =
      for item <- items(root, :waiting) do
        recommended = if r = item.data["recommended"], do: "; recommended: #{r}", else: ""

        %{
          time: item.inserted_at,
          id: item.id,
          name: item.key || short(item.id),
          to: item.addressee,
          text:
            "#{item.addressee} #{item_line(item, recommended, " (#{item.key || short(item.id)})")}#{answer_cause(item)}",
          kind: item.kind,
          group: if(item.kind == "alert", do: "alert #{class(item)}", else: item.kind),
          class: class(item),
          critical: item.severity == "critical"
        }
      end

    # An idle host comes first, whatever its age (`coding-loop/FR-435`).
    rows =
      Enum.sort_by(asks ++ items, &{&1.kind != "host_idle", stamp(&1.time), &1.id})

    counts =
      rows
      |> Enum.frequencies_by(& &1.to)
      |> Enum.sort()
      |> Enum.map_join(", ", fn {addressee, n} -> "#{addressee} #{n}" end)

    title = if rows == [], do: "waiting", else: "waiting (#{length(rows)}: #{counts})"

    {critical, rows} = Enum.split_with(rows, & &1.critical)

    above =
      if critical == [], do: [], else: ["#{length(critical)} of them critical, listed above"]

    waits(title, waiting_groups(rows), above ++ orphans(root, now))
  end

  # By addressee and kind, the newest row first; the groups in the order of
  # `rank/1`, then of their newest row.
  defp waiting_groups(rows) do
    for {{to, label}, rows} <-
          rows |> Enum.reverse() |> Enum.sort_by(&rank/1) |> grouped_by(&{&1.to, &1.group}) do
      rows
      |> Enum.map(& &1.text)
      |> group(hd(rows).class, "#{to} #{label}", "mix lagrange.loop inbox --for #{to}")
      |> named(to, hd(rows).kind, rows)
    end
  end

  # What a person is asked keeps its name when its row is left out.
  defp named(group, "person", kind, rows) when kind != "alert",
    do: Map.put(group, :names, Enum.map(rows, & &1.name))

  defp named(group, _to, _kind, _rows), do: group

  # An idle host, what a person is asked, the asks of the others, the rest.
  defp rank(%{kind: "host_idle"}), do: 0
  defp rank(%{to: "person", kind: kind}) when kind != "alert", do: 1
  defp rank(%{kind: kind}) when kind in ["ask", "question"], do: 2
  defp rank(_row), do: 3

  # `coding-loop/FR-10466`: the runs of ended loops waiting with no ask, the next tick withdraws.
  defp orphans(root, now) do
    case Inbox.orphans(root, now) do
      [] -> []
      runs -> ["orphans: #{length(runs)} waiting run(s) with no ask in ended loops"]
    end
  end

  defp answer_cause(%{kind: "host_idle", data: %{"cause" => id}}),
    do: " (mix lagrange.loop answer --cause #{id} TEXT)"

  defp answer_cause(_item), do: ""

  defp notices(root), do: Enum.map(items(root, :notices), &item_line(&1, ""))

  # Open items oldest first: those that wait on a decision, or the notices.
  # A `raised` item folds the repeats of a run's ask (`coding-loop/FR-363`),
  # which the waiting asks already list, so it is no row of its own.
  defp items(root, which) do
    kinds = ["notice", "digest"]

    Item
    |> Ash.Query.filter(repo_root == ^root and is_nil(closed_at) and is_nil(target))
    |> Ash.Query.filter(kind != "raised")
    |> then(fn query ->
      if which == :notices,
        do: Ash.Query.filter(query, kind in ^kinds),
        else: Ash.Query.filter(query, kind not in ^kinds)
    end)
    |> Ash.Query.sort(inserted_at: :asc, id: :asc)
    |> Ash.Query.load(:severity)
    |> Ash.read!()
  end

  defp item_line(item, recommended, name \\ "") do
    head = Enum.join(Enum.reject([item.kind, item.change, item.task], &is_nil/1), " ")
    evidence = if item.evidence, do: " (#{item.evidence})", else: ""
    "#{head} since #{at(item.inserted_at)}#{name}: #{item.reason}#{recommended}#{evidence}"
  end

  defp stamp(time), do: DateTime.to_unix(time, :microsecond)

  defp holds(root) do
    Hold
    |> Ash.Query.filter(is_nil(lifted_at))
    |> Ash.Query.filter(is_nil(repo_root) or repo_root == ^root)
    |> Ash.Query.sort(inserted_at: :asc, id: :asc)
    |> Ash.read!()
    |> Enum.map(&"hold #{&1.target} by #{&1.by} since #{at(&1.inserted_at)}: #{&1.reason}")
  end

  defp budget(config) do
    budget = config[:budget] || []

    "budget: weekly_tokens #{inspect(budget[:weekly_tokens])}, reserve #{inspect(budget[:reserve])}"
  end

  # The settings as the base ref holds them, read through git, not the worktree.
  @doc """
  The validated `loop:` section the brief of `root` reads: the one
  committed at the base (`:base`, default `Gatehouse.Base.ref/1`), the
  defaults when the base has none.
  """
  @spec config(Path.t(), keyword()) :: keyword()
  def config(root, opts \\ []) do
    base = opts[:base] || Gatehouse.Base.ref(root)
    base_config(root, Git.commit(root, base) || "")
  end

  defp base_config(root, sha) do
    with true <- sha != "",
         {:ok, source} <- Git.run(root, ["show", "#{sha}:.gatehouse.exs"]),
         {config, _} <- Code.eval_string(source),
         section when is_list(section) <- Gatehouse.Config.validate(config)[:loop] do
      section
    else
      _ -> Config.validate([])
    end
  end

  defp hash(text),
    do: :sha256 |> :crypto.hash(text) |> Base.encode16(case: :lower) |> String.slice(0, 16)

  defp short(id), do: String.slice(id, 0, 8)

  defp at(time), do: Calendar.strftime(time, "%Y-%m-%d %H:%M:%SZ")

  defp entry(root, kind, key) do
    LedgerEntry
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == ^kind and key == ^key)
    |> Ash.read_one!()
  end

  @doc """
  The person, surface and session an act of `opts` is recorded under:
  `:person` (default `person/0`), `:surface` (default `cli`) and
  `:session` (default `LAGRANGE_SESSION_ID`).
  """
  @spec by(keyword()) :: %{person: String.t(), surface: String.t(), session: String.t() | nil}
  def by(opts) do
    %{
      person: Keyword.get_lazy(opts, :person, &person/0),
      surface: Keyword.get(opts, :surface, "cli"),
      session: Keyword.get_lazy(opts, :session, fn -> Lagrange.Env.get("LAGRANGE_SESSION_ID") end)
    }
  end

  defp recorded(nil, {:ok, entry}, _by, _act), do: {:ok, entry}

  defp recorded(root, {:ok, entry}, by, act) do
    Ash.create!(
      Event,
      %{
        repo_root: root,
        kind: "ledger",
        data: %{
          "act" => act,
          "entry" => "#{entry.kind} #{entry.key}",
          "rev" => entry.rev,
          "person" => by.person,
          "surface" => by.surface,
          "session" => by.session
        }
      },
      action: :record
    )

    {:ok, entry}
  end

  defp recorded(_root, {:error, error}, _by, _act), do: {:error, reason(error)}

  defp reason(%{errors: [_ | _] = errors}), do: Enum.map_join(errors, "; ", &reason/1)
  defp reason(%{message: message}) when is_binary(message), do: message
  defp reason(text) when is_binary(text), do: text
  defp reason(error), do: Exception.message(error)
end
