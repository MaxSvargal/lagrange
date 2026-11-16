defmodule LagrangeWeb.Shell.Transcript.Presenter do
  use Gettext, backend: LagrangeWeb.Gettext

  @moduledoc """
  The transcript's fold: run events, platform notes, revisions and directives
  in, drawn turns out (ADR 0005 L2b).

  Nothing here touches a socket and nothing here renders. `fold/7` and `fold_tail/2`
  are the whole of it -- every other public function is a fact about a row that both
  the slice holding the feed and the component drawing it have to agree on,
  and agreeing means one definition.

  Why a row is keyed as it is, why a merge is by `merge_key/2` and not `seq`,
  and why progressive prose accumulates are in the comments beside each function.
  """
  @moduledoc tier: :extension

  alias Lagrange.Engine.Role
  alias LagrangeWeb.Shell.Panes
  alias LagrangeWeb.Shell.PartialJson
  alias LagrangeWeb.Shell.Wording

  @typedoc """
  A sentence the platform said about the run, held for the transcript to draw.

  `after_seq` is the newest event's `seq` at the moment the note was made, and
  is what interleaves it correctly; `nil` means "before
  anything now in the feed" and `:infinity` means "after all of it". `at` is
  monotonic and orders notes among themselves, which `after_seq` alone cannot
  when two are made back to back.
  """
  @type note :: %{
          at: pos_integer(),
          after_seq: integer() | :infinity | nil,
          text: String.t(),
          tone: :refusal | :outcome,
          link: String.t() | nil,
          occurred_at: DateTime.t() | nil
        }

  @typedoc """
  The feed folded into turns, held with what it takes to fold only what
  arrives next. Read it with `folded/1` and `refolded_from/1`.
  """
  @opaque fold :: map()

  @no_segments {%{}, MapSet.new()}

  @doc """
  The feed, its platform notes, the prompt, revisions, directives and earlier
  runs, folded into turns and held as a `t:fold/0` that `fold_tail/2` can step
  forward. `folded/1` reads the turns.

  `previous`, a fold of the same conversation, lends its reading of `history`
  when that is the same list: an earlier run's rows, roles and files are read
  once, when the history is assigned, rather than on every fold.
  """
  @spec fold(
          [map()],
          [note()],
          String.t() | map() | nil,
          [map()],
          [map()],
          [map()],
          fold() | nil,
          Panes.t() | nil
        ) :: fold()
  def fold(
        events,
        notes \\ [],
        prompt \\ nil,
        revisions \\ [],
        directives \\ [],
        history \\ [],
        previous \\ nil,
        panes \\ nil
      ) do
    hist =
      case previous do
        %{ctx: %{history: held, hist: hist}} when held === history -> hist
        _none -> read_history(history)
      end

    {timed, untimed} =
      Enum.split_with(floats(revisions, directives, panes), &match?({%DateTime{}, _}, &1))

    build(events, %{
      notes: notes,
      prompt: prompt,
      history: history,
      hist: hist,
      timed: Enum.sort_by(timed, &elem(&1, 0), DateTime),
      untimed: Enum.flat_map(untimed, &elem(&1, 1))
    })
  end

  @doc """
  `fold` with `delivered` appended to its events: what `fold/7` draws for
  the whole feed, having refolded only the turns the delivery can change.
  """
  @spec fold_tail(fold(), [map()]) :: fold()
  def fold_tail(fold, []), do: %{fold | from: fold.count, at: 0, dropped: [], refolded: []}

  def fold_tail(%{incremental?: true} = fold, delivered) do
    if ascends?(delivered, fold.last_seq),
      do: tail(fold, delivered),
      else: rebuild(fold, delivered)
  end

  def fold_tail(fold, delivered), do: rebuild(fold, delivered)

  @doc """
  The turns `fold` holds, each paired with the dom id it is drawn under -- the
  shape `@streams.transcript_turns` enumerates.
  """
  @spec folded(fold()) :: [{String.t(), map()}]
  def folded(fold), do: fold |> held() |> Enum.map(&drawn/1)

  @doc "The index of the first turn the last step refolded; `0` for a whole fold."
  @spec refolded_from(fold()) :: non_neg_integer()
  def refolded_from(fold), do: fold.from

  @doc """
  How many leading rows of the first refolded turn the last step kept as they
  were: `0` when it refolded that turn whole, more when it cut inside it.
  The first turn of both
  halves of a refold holds those rows unchanged; what changed is below.
  """
  @spec refolded_at(fold()) :: non_neg_integer()
  def refolded_at(fold), do: fold.at

  @doc "How many turns `fold` holds."
  @spec turn_count(fold()) :: non_neg_integer()
  def turn_count(fold), do: fold.count

  @doc """
  The turns `fold` holds, each in the fold's own shape (`turn_rows/2` reads their
  rows). Cheaper than `folded/1`, which copies every row.
  """
  @spec held(fold()) :: [{String.t(), map()}]
  def held(fold), do: Enum.reverse(fold.pairs_rev)

  @doc "`refolded/1` in the fold's own shape; `changed_rows/1` says which rows moved."
  @spec held_refolded(fold()) :: {[{String.t(), map()}], [{String.t(), map()}]}
  def held_refolded(fold), do: {fold.dropped, fold.refolded}

  @doc "A held turn's rows from index `from` down, in order."
  @spec turn_rows(map(), non_neg_integer()) :: [map()]
  def turn_rows(turn, from \\ 0),
    do: turn.rows_rev |> Enum.take(turn.size - from) |> Enum.reverse()

  @doc "A held turn without its rows: what is drawn around them."
  @spec header(map()) :: map()
  def header(turn), do: turn |> Map.drop([:rows_rev, :size]) |> Map.put(:source?, source?(turn))

  defp source?(%{rows_rev: [_ | _] = rows}), do: Enum.all?(rows, &Map.get(&1, :source?, false))
  defp source?(_turn), do: false

  @doc """
  Row by row, what the last step changed in each turn it refolded, for a pane
  that holds each turn's rows as a stream:

    * `rows` -- the rows to (re)draw: those that differ from the rows drawn
      under the same dom id, looked at from `refolded_at/1` in the first
      turn and in full in every other;
    * `gone` -- the row dom ids those rows no longer include;
    * `reset?` -- the rows cannot be appended in order (a new row sits above
      one already drawn, or the turn is new), so draw them all afresh;
    * `closed` (once, in the answer's second element) -- the disclosure ids
      no row carries any more.
  """
  @spec changed_rows(fold()) :: {[map()], MapSet.t()}
  def changed_rows(fold) do
    before = Map.new(fold.dropped)
    changes = Enum.flat_map(sent(fold.refolded, fold.at), &changed_turn(&1, before))
    {changes, MapSet.difference(carried(fold.dropped, fold.at), carried(fold.refolded, fold.at))}
  end

  @doc "`changed_rows/1` for one held turn against the turns `drawn` holds."
  @spec redrawn_turn({String.t(), map()}, %{String.t() => map()}) :: [map()]
  def redrawn_turn({dom_id, turn}, drawn),
    do: changed_turn({dom_id, turn, 0, turn_rows(turn)}, drawn)

  defp sent(pairs, at) do
    pairs
    |> Enum.with_index()
    |> Enum.map(fn {{dom_id, turn}, index} ->
      from = if index == 0, do: at, else: 0
      {dom_id, turn, from, turn_rows(turn, from)}
    end)
  end

  defp carried(pairs, at) do
    pairs
    |> sent(at)
    |> Enum.flat_map(&elem(&1, 3))
    |> Enum.flat_map(&call_ids/1)
    |> MapSet.new()
  end

  defp changed_turn({dom_id, turn, from, rows}, before) do
    case Map.fetch(before, dom_id) do
      {:ok, was} -> redrawn(dom_id, turn, rows, turn_rows(was, from), header(was))
      :error -> [afresh(dom_id, turn)]
    end
  end

  defp redrawn(dom_id, turn, rows, rows_was, header_was) do
    new = Enum.map(rows, &row_dom_id/1)
    old = Enum.map(rows_was, &row_dom_id/1)
    {drawn, kept} = {MapSet.new(old), MapSet.new(new)}
    header = header(turn)

    in_order? =
      Enum.filter(new, &MapSet.member?(drawn, &1)) == Enum.filter(old, &MapSet.member?(kept, &1)) and
        new
        |> Enum.drop_while(&MapSet.member?(drawn, &1))
        |> Enum.all?(&(not MapSet.member?(drawn, &1)))

    cond do
      header == header_was and rows == rows_was ->
        []

      in_order? ->
        was = Map.new(rows_was, &{row_dom_id(&1), &1})
        changed = Enum.reject(rows, &(Map.get(was, row_dom_id(&1)) == &1))
        [%{dom_id: dom_id, turn: header, rows: changed, gone: old -- new, reset?: false}]

      true ->
        [afresh(dom_id, turn)]
    end
  end

  defp afresh(dom_id, turn),
    do: %{dom_id: dom_id, turn: header(turn), rows: turn_rows(turn), gone: [], reset?: true}

  defp drawn({dom_id, turn}),
    do: {dom_id, turn |> header() |> Map.put(:rows, Enum.reverse(turn.rows_rev))}

  defp read_history(history) do
    earlier = Enum.flat_map(history, & &1.events)

    %{
      roles: stage_roles(earlier),
      files: recorded_files(earlier),
      runs: Enum.map(history, &history_rows/1),
      paths: earlier |> Enum.flat_map(&mentioned_paths/1) |> MapSet.new(),
      stages: earlier |> Enum.map(&Map.get(&1, :stage_id)) |> MapSet.new()
    }
  end

  defp history_rows(%{run: run, events: events, source?: true}) do
    {%{"text" => run.instruction, "source" => true}
     |> prompt_row("prompt-#{run.id}")
     |> Enum.map(&Map.put(&1, :source?, true)),
     events |> rows() |> Enum.map(&Map.put(&1, :source?, true))}
  end

  defp history_rows(%{run: run, events: events} = entry),
    do:
      {%{"text" => run.instruction, "fork_run" => run.id}
       |> with_attachments(entry)
       |> prompt_row("prompt-#{run.id}"), rows(events)}

  defp with_attachments(payload, %{attachments: [_ | _] = attachments}),
    do: Map.put(payload, "attachments", attachments)

  defp with_attachments(payload, _entry), do: payload

  defp build(events, ctx) do
    {annotated, seg} = events |> Enum.with_index() |> annotate(@no_segments)
    {backs, first} = backs(annotated, %{})
    {path_refs, stage_refs} = refs(annotated, backs, %{}, %{})
    roles = stage_roles(events, ctx.hist.roles)
    files = Enum.reduce(events, ctx.hist.files, &record_files/2)

    head =
      Enum.flat_map(ctx.hist.runs, fn {prompt, rows} -> prompt ++ reachable(rows, files) end) ++
        prompt_row(ctx.prompt)

    spine = Enum.map(head, &{&1, nil}) ++ events_spine(annotated, files, ctx.notes)

    {pairs, metas} =
      assemble(spine, {nil, false, :none}, ctx.timed, ctx.untimed, roles, {false, nil})

    %{
      ctx: ctx,
      incremental?: ascends?(events, nil),
      events_rev: Enum.reverse(events),
      n: length(events),
      last_seq: last_seq(events),
      seg: seg,
      first: first,
      backs_rev: Enum.reverse(backs),
      roles: roles,
      files: files,
      path_refs: path_refs,
      stage_refs: stage_refs,
      pairs_rev: Enum.reverse(pairs),
      metas_rev: Enum.reverse(metas),
      count: length(pairs),
      from: 0,
      at: 0,
      dropped: [],
      refolded: pairs
    }
  end

  defp rebuild(fold, delivered) do
    rebuilt = build(Enum.reverse(fold.events_rev, delivered), fold.ctx)
    %{rebuilt | dropped: held(fold)}
  end

  defp tail(fold, delivered) do
    {annotated, seg} = delivered |> Enum.with_index(fold.n) |> annotate(fold.seg)
    {backs, first} = backs(annotated, fold.first)
    {path_refs, stage_refs} = refs(annotated, backs, fold.path_refs, fold.stage_refs)
    merged = merged_into(annotated, backs)
    roles = stage_roles(delivered, fold.roles)
    written = Enum.reduce(delivered, %{}, &record_files/2)
    opened = written |> Map.keys() |> Enum.reject(&Map.has_key?(fold.files, &1))
    renamed = renamed_stages(delivered, fold.roles, roles)
    hist = fold.ctx.hist

    if Enum.any?(opened, &MapSet.member?(hist.paths, &1)) or renamed != [] do
      rebuild(fold, delivered)
    else
      bound =
        Enum.min(
          backs ++
            superseded(fold.events_rev, fold.n, delivered) ++
            Enum.map(opened, &Map.get(path_refs, &1, :infinity)) ++
            Enum.map(renamed, &Map.get(stage_refs, &1, :infinity))
        )

      state = %{
        fold
        | events_rev: Enum.reverse(delivered, fold.events_rev),
          n: fold.n + length(delivered),
          last_seq: last_seq(delivered),
          seg: seg,
          first: first,
          backs_rev: Enum.reverse(backs, fold.backs_rev),
          roles: roles,
          files: Map.merge(fold.files, written),
          path_refs: path_refs,
          stage_refs: stage_refs
      }

      top = {state.backs_rev, state.n - 1, bound}

      case bound >= 0 && cut(state.metas_rev, state.count - 1, top, merged, state) do
        none when none in [nil, false] -> rebuild(fold, delivered)
        {turn, meta, unit} -> refold(state, turn, meta, unit)
      end
    end
  end

  defp renamed_stages(delivered, before, now) do
    delivered
    |> Enum.filter(&(Map.get(&1, :kind) == :stage_started))
    |> Enum.map(&Map.get(&1, :stage_id))
    |> Enum.uniq()
    |> Enum.filter(&(is_binary(&1) and Map.get(before, &1) != Map.get(now, &1)))
  end

  defp merged_into(annotated, backs) do
    annotated
    |> Enum.zip(backs)
    |> Enum.reduce(:infinity, fn {{_event, k, _before, _ordinal}, back}, earliest ->
      if back < k, do: min(earliest, back), else: earliest
    end)
  end

  defp cut([], _turn, _top, _merged, _state), do: nil

  defp cut([meta | rest], turn, top, merged, state) do
    case cut_rows(meta.units_rev, top, merged, state) do
      {:cut, unit} -> {turn, meta, unit}
      {:up, top} -> cut(rest, turn - 1, top, merged, state)
    end
  end

  defp cut_rows([], top, _merged, _state), do: {:up, top}

  defp cut_rows([%{start: nil} | rest], top, merged, state),
    do: cut_rows(rest, top, merged, state)

  defp cut_rows([%{start: start, at: at} = unit | rest], {backs, index, bound}, merged, state) do
    {backs, index, bound} = reach(backs, index, start.k, bound)

    if bound >= start.k and (at == 0 or merged > start.k) and
         not (start.pending and state.ctx.timed != []) do
      {:cut, unit}
    else
      cut_rows(rest, {backs, index, bound}, merged, state)
    end
  end

  defp reach([back | rest], index, k, bound) when index >= k,
    do: reach(rest, index - 1, k, min(bound, back))

  defp reach(backs, index, _k, bound), do: {backs, index, bound}

  defp refold(state, turn, meta, %{start: start, at: at} = unit) do
    events = state.events_rev |> Enum.take(state.n - start.k) |> Enum.reverse()
    since = hd(events).seq
    {annotated, _seg} = events |> Enum.with_index(start.k) |> annotate(start.seg)
    notes = Enum.filter(state.ctx.notes, &((&1.after_seq || -1) >= since))
    spine = events_spine(annotated, state.files, notes)

    {dropped, kept} = Enum.split(state.pairs_rev, state.count - turn)

    head =
      if at > 0 do
        {_dom_id, drawn} = List.last(dropped)

        %{
          turn: drawn,
          at: at,
          role: unit.role,
          units_rev: Enum.drop(meta.units_rev, meta.size - at)
        }
      end

    {pairs, metas} =
      assemble(
        spine,
        {start.high, start.pending, meta.prev},
        state.ctx.timed,
        state.ctx.untimed,
        state.roles,
        {true, head}
      )

    %{
      state
      | pairs_rev: Enum.reverse(pairs, kept),
        metas_rev: Enum.reverse(metas, Enum.drop(state.metas_rev, state.count - turn)),
        count: turn + length(pairs),
        from: turn,
        at: at,
        dropped: Enum.reverse(dropped),
        refolded: pairs
    }
  end

  defp ascends?(events, last) do
    Enum.reduce_while(events, last, fn
      %{seq: seq, kind: kind}, previous
      when is_integer(seq) and kind != :person_prompt and (is_nil(previous) or seq > previous) ->
        {:cont, seq}

      _out_of_order, _previous ->
        {:halt, :out_of_order}
    end) != :out_of_order
  end

  defp last_seq([]), do: nil
  defp last_seq(events), do: events |> List.last() |> Map.get(:seq)

  defp annotate(indexed, seg) do
    Enum.map_reduce(indexed, seg, fn {event, k}, {ordinals, interrupted} = before ->
      if undrawn?(event) do
        {{event, k, before, :undrawn}, before}
      else
        {{event, ordinal}, next} = step(event, segment_scope(event), ordinals, interrupted)
        {{event, k, before, ordinal}, next}
      end
    end)
  end

  defp backs(annotated, first) do
    Enum.map_reduce(annotated, first, fn
      {_event, k, _before, :undrawn}, first ->
        {k, first}

      {event, k, _before, ordinal}, first ->
        case merge_key(event, ordinal) do
          nil ->
            {k, first}

          key ->
            case Map.fetch(first, key) do
              {:ok, back} -> {back, first}
              :error -> {k, Map.put(first, key, k)}
            end
        end
    end)
  end

  defp refs(annotated, backs, paths, stages) do
    annotated
    |> Enum.zip(backs)
    |> Enum.reduce({paths, stages}, fn {{event, _k, _before, _ordinal}, back}, {paths, stages} ->
      paths =
        event
        |> mentioned_paths()
        |> Enum.reduce(paths, &Map.update(&2, &1, back, fn was -> min(was, back) end))

      stages =
        case Map.get(event, :stage_id) do
          stage_id when is_binary(stage_id) ->
            Map.update(stages, stage_id, back, &min(&1, back))

          _none ->
            stages
        end

      {paths, stages}
    end)
  end

  defp mentioned_paths(%{kind: :tool_call, payload: payload}) do
    case field(payload, "input") do
      input when is_map(input) ->
        for key <- ["file_path", "path", :file_path, :path],
            path = Map.get(input, key),
            is_binary(path),
            do: path

      _none ->
        []
    end
  end

  defp mentioned_paths(_event), do: []

  defp events_spine(annotated, files, notes) do
    drawn = Enum.reject(annotated, &match?({_event, _k, _before, :undrawn}, &1))
    passed = drawn |> Enum.map(&elem(&1, 0)) |> passed()

    drawn =
      Enum.reject(drawn, fn {e, _k, _b, _o} -> MapSet.member?(passed, {e.run_id, e.seq}) end)

    merged =
      Enum.reduce(drawn, %{}, fn {event, _k, _b, ordinal}, acc ->
        collect({event, ordinal}, acc)
      end)

    {rows, _placed} =
      Enum.reduce(drawn, {[], MapSet.new()}, fn {event, k, before, ordinal}, {rows, placed} ->
        start = %{k: k, seg: before}

        case merge_key(event, ordinal) do
          nil ->
            {[{event, start} | rows], placed}

          key ->
            if MapSet.member?(placed, key) do
              {rows, placed}
            else
              row = %{event | payload: Map.fetch!(merged, key)}
              {[{row, start} | rows], MapSet.put(placed, key)}
            end
        end
      end)

    rows
    |> Enum.reverse()
    |> Enum.map(fn
      {%{kind: :tool_call} = row, start} ->
        {Map.put(row, :file, openable(row.payload, files)), start}

      tagged ->
        tagged
    end)
    |> interleave_tagged(notes)
  end

  defp interleave_tagged(rows, []), do: rows

  defp interleave_tagged(rows, notes) do
    keyed = Enum.map(rows, fn {row, _start} = tagged -> {{row.seq, 0, 0}, tagged} end)
    noted = Enum.map(notes, &{{&1.after_seq || -1, 1, &1.at}, {note_row(&1), nil}})

    (keyed ++ noted)
    |> Enum.sort_by(&elem(&1, 0))
    |> Enum.map(&elem(&1, 1))
  end

  defp assemble(spine, {high, pending, prev}, timed, untimed, roles, {tail?, head}) do
    {spine, _left} =
      Enum.map_reduce(spine, {high, pending}, fn {row, start}, {high, pending} ->
        start = start && Map.merge(start, %{high: high, pending: pending})
        {{row, start}, advance(row, high, pending)}
      end)

    spine
    |> weave_tagged(timed, untimed, high, tail?)
    |> fold_tagged(roles)
    |> tagged_turns(roles)
    |> join_head(head)
    |> Enum.map_reduce(prev, fn {turn, units_rev, size}, prev ->
      {named, next} = name_change(turn, prev)
      {{{dom_id(named), named}, %{prev: prev, size: size, units_rev: units_rev}}, next}
    end)
    |> elem(0)
    |> Enum.unzip()
  end

  defp fold_tagged(tagged, roles) do
    tagged
    |> fold_pairs(&foldable?/1, &group/1, roles)
    |> fold_pairs(&groupable_tool?/1, &tool_group/1, roles)
  end

  defp fold_pairs(tagged, fold?, fold, roles) do
    tagged
    |> Enum.chunk_by(fn {row, _start} -> {fold?.(row), speaker(row, roles)} end)
    |> Enum.flat_map(fn [{first, start} | _rest] = chunk ->
      if fold?.(first),
        do: [{hd(fold.(Enum.map(chunk, &elem(&1, 0)))), start}],
        else: chunk
    end)
  end

  defp tagged_turns(tagged, roles) do
    tagged
    |> Enum.chunk_by(fn {row, _start} -> speaker(row, roles) end)
    |> Enum.map(fn [{first, _start} | _rest] = chunk ->
      author = authored_by(first.kind)

      {units_rev, {rows_rev, size, role}} =
        Enum.reduce(chunk, {[], {[], 0, nil}}, fn {row, start}, {units, {rows, at, role}} ->
          {[%{start: start, at: at, role: role} | units],
           {[row | rows], at + 1, role || Map.get(roles, Map.get(row, :stage_id))}}
        end)

      turn = %{
        author: author,
        label: attribution(author),
        role: role,
        designer: designer(first),
        key: "#{first.run_id}-#{first.seq}",
        rows_rev: rows_rev,
        size: size
      }

      {turn, units_rev, size}
    end)
  end

  defp speaker(row, roles) do
    author = authored_by(row.kind)
    role = if author == "model", do: Map.get(roles, Map.get(row, :stage_id))
    {author, designer(row), role}
  end

  defp join_head(turns, nil), do: turns

  defp join_head([{turn, _units_rev, _size} | _rest] = turns, head)
       when turn.author != head.turn.author or turn.designer != head.turn.designer or
              (turn.author == "model" and turn.role != head.role),
       do: join_head([], head) ++ turns

  defp join_head([], head) do
    drawn = head.turn
    kept = %{Map.delete(drawn, :role_label) | role: head.role, size: head.at}

    [
      {%{kept | rows_rev: Enum.drop(drawn.rows_rev, drawn.size - head.at)}, head.units_rev,
       head.at}
    ]
  end

  defp join_head([{turn, units_rev, size} | rest], head) do
    drawn = head.turn

    joined = %{
      turn
      | author: drawn.author,
        label: drawn.label,
        designer: Map.get(drawn, :designer),
        key: drawn.key,
        role: head.role || turn.role,
        rows_rev: turn.rows_rev ++ Enum.drop(drawn.rows_rev, drawn.size - head.at),
        size: head.at + turn.size
    }

    units_rev =
      Enum.map(units_rev, &%{&1 | at: &1.at + head.at, role: head.role || &1.role}) ++
        head.units_rev

    [{joined, units_rev, head.at + size} | rest]
  end

  defp advance(row, high, pending) do
    case row_time(row) do
      %DateTime{} = at -> {latest(high, at), false}
      nil -> {high, pending or Map.get(row, :kind) == :person_prompt}
    end
  end

  defp latest(nil, at), do: at
  defp latest(high, at), do: if(DateTime.compare(at, high) == :lt, do: high, else: at)

  defp weave_tagged(spine, [], [], _high, _tail?), do: spine

  defp weave_tagged(spine, timed, untimed, high, tail?) do
    anchors =
      spine
      |> Enum.map(&elem(&1, 0))
      |> borrow_from_next()
      |> borrow_from_previous(high)
      |> clamp(high)

    placed = Enum.group_by(timed, &insertion_index(anchors, elem(&1, 0)), &elem(&1, 1))
    placed = if tail?, do: Map.delete(placed, 0), else: placed
    floated = &(&1 |> Enum.concat() |> Enum.map(fn row -> {row, nil} end))

    spine
    |> Enum.with_index()
    |> Enum.flat_map(fn {tagged, index} -> floated.(Map.get(placed, index, [])) ++ [tagged] end)
    |> Kernel.++(floated.(Map.get(placed, length(spine), [])))
    |> Kernel.++(Enum.map(untimed, &{&1, nil}))
  end

  defp stage_roles(events, table \\ %{}) do
    Enum.reduce(events, table, fn event, table ->
      with :stage_started <- Map.get(event, :kind),
           stage_id when is_binary(stage_id) <- Map.get(event, :stage_id),
           {:ok, role} <- Role.match(field(Map.get(event, :payload) || %{}, "role")) do
        Map.put(table, stage_id, role)
      else
        _not_a_dispatch -> table
      end
    end)
  end

  @doc """
  The last thing any stage of this run said it would be doing, or `nil` when no
  stage has said anything yet.

  A fold and not a tracked stage id: a value derived from the feed is
  recomputed from the feed, so the live path and the reload path cannot hold
  two answers.

  ⚠️ A plan REPLACES the open set and nothing clears it --
  the lines outlive the stage that wrote them, because dropping them at
  `:stage_finished` left the generic label showing for more of the run than
  the lines were (the dev-feed timings re-homed by
  `extract-the-transcript-slice` 3.1). `S6` falls out of the fold, since a
  later stage's plan is later in the list; `S7` is the slot's own business.

  ⚠️ The lines are read from inside the plan map rather than beside it,
  which is why they need no persistence, no event kind and no merge rule --
  and why `Plan.steps/1` does not see them.
  """
  @spec waiting_lines([map()]) :: [String.t()] | nil
  def waiting_lines(events) when is_list(events), do: waiting_lines(events, nil)

  def waiting_lines(_other), do: nil

  @doc """
  `waiting_lines/1` stepped forward from `open`, what the events before
  `events` folded to:
  `waiting_lines(later, waiting_lines(earlier))` is
  `waiting_lines(earlier ++ later)`, so a live run reads each event once.
  """
  @spec waiting_lines([map()], [String.t()] | nil) :: [String.t()] | nil
  def waiting_lines(events, open) when is_list(events) do
    Enum.reduce(events, open, fn
      %{kind: :plan} = event, open ->
        case lines_of(event) do
          [] -> open
          lines -> lines
        end

      _other, open ->
        open
    end)
  end

  @doc """
  Whether a `:terminal` event is among `events`, or `seen` already said one
  arrived earlier. The flag a live
  run raises once, rather than a scan of the whole feed on every event.
  """
  @spec ended?([map()], boolean()) :: boolean()
  def ended?(events, seen \\ false)
  def ended?(_events, true), do: true
  def ended?(events, false), do: Enum.any?(events, &(Map.get(&1, :kind) == :terminal))

  defp lines_of(%{payload: payload}) do
    case payload |> field("plan") |> field("waiting") do
      values when is_list(values) ->
        values
        |> Enum.filter(&is_binary/1)
        |> Enum.map(&String.trim/1)
        |> Enum.reject(&(&1 == ""))

      _absent ->
        []
    end
  end

  defp lines_of(_event), do: []

  @doc false
  def recorded_files(events), do: Enum.reduce(events, %{}, &record_files/2)

  @file_paths ["file_path", "path"]
  @file_contents ["content", "contents"]

  defp record_files(%{kind: :tool_call, payload: payload} = event, files) do
    with name when is_binary(name) <- field(payload, "name"),
         true <- String.downcase(name) in ~w(write edit),
         input when is_map(input) <- field(payload, "input") do
      put_file(files, input, event)
    else
      _not_a_write -> files
    end
  end

  defp record_files(%{kind: :handoff, payload: payload} = event, files) do
    payload
    |> field("input")
    |> field("handoff")
    |> field("output")
    |> field("files")
    |> List.wrap()
    |> Enum.reduce(files, fn
      file, acc when is_map(file) -> put_file(acc, file, event)
      _not_a_file, acc -> acc
    end)
  end

  defp record_files(_event, files), do: files

  defp put_file(files, source, event) do
    with path when is_binary(path) and path != "" <- first_field(source, @file_paths),
         {:ok, contents} <- contents(source, event) do
      Map.put(files, path, contents)
    else
      _incomplete -> files
    end
  end

  defp contents(source, event) do
    case first_field(source, @file_contents) do
      contents when is_binary(contents) -> {:ok, contents}
      nil -> if field(source, "archived") == true, do: {:ok, {:archived, event.run_id}}
      _other -> nil
    end
  end

  defp first_field(source, keys), do: Enum.find_value(keys, &field(source, &1))

  defp reachable(rows, files) do
    Enum.map(rows, fn
      %{kind: :tool_call} = row -> Map.put(row, :file, openable(row.payload, files))
      row -> row
    end)
  end

  defp openable(payload, files) do
    with path when is_binary(path) <-
           Wording.tool_file(field(payload, "name"), field(payload, "input")),
         true <- Map.has_key?(files, path) do
      path
    else
      _unreachable -> nil
    end
  end

  @doc false
  def dom_id(turn), do: "studio-transcript-turn-#{turn.key}"

  @doc false
  def row_dom_id(%{kind: :tool_group} = row),
    do: "studio-transcript-tools-#{row.run_id}-#{row.seq}"

  def row_dom_id(row), do: "studio-transcript-event-#{row.run_id}-#{row.seq}"

  @doc false
  def row_part(%{kind: :tool_group}), do: "transcript-tool-group"
  def row_part(_row), do: "transcript-event"

  @doc false
  def call_ids(%{kind: :tool_group, events: events}), do: Enum.map(events, &tool_dom_id/1)
  def call_ids(%{kind: :tool_call} = row), do: [tool_dom_id(row)]
  def call_ids(_row), do: []

  @doc false
  def tool_dom_id(event), do: "studio-transcript-tool-#{event.run_id}-#{event.seq}"

  defp rows(events) do
    segmented =
      events
      |> Enum.reject(&undrawn?/1)
      |> without_passed()
      |> segment()

    merged = Enum.reduce(segmented, %{}, &collect/2)

    {rows, _drawn} = Enum.reduce(segmented, {[], MapSet.new()}, &place(&1, &2, merged))

    Enum.reverse(rows)
  end

  defp undrawn?(%{kind: :harness_event, payload: payload}),
    do: not drawn_notice?(payload)

  defp undrawn?(%{kind: kind}) when kind in [:phase_changed, :stage_skipped, :artifact_recorded],
    do: true

  defp undrawn?(%{kind: :plan}), do: true

  defp undrawn?(%{kind: kind} = event) when kind in [:stage_started, :stage_finished],
    do: is_nil(cause(event))

  defp undrawn?(_event), do: false

  @noticed_subtypes ~w(api_retry compact_boundary thinking_tokens variant_ended)

  defp without_passed(events) do
    passed = passed(events)
    Enum.reject(events, &MapSet.member?(passed, {&1.run_id, &1.seq}))
  end

  # A thinking notice is drawn only while it is its speaker's
  # latest row, and an open gate's waiting sentence only once it is decided.
  defp passed(events) do
    {passed, _spoke} =
      events
      |> Enum.reverse()
      |> Enum.reduce({MapSet.new(), MapSet.new()}, fn event, {passed, spoke} ->
        speaker = speaker(event)

        if thinking?(event) and MapSet.member?(spoke, speaker),
          do: {MapSet.put(passed, {event.run_id, event.seq}), spoke},
          else: {passed, MapSet.put(spoke, speaker)}
      end)

    events
    |> Enum.filter(&gate_event?/1)
    |> Enum.group_by(& &1.run_id)
    |> Enum.reduce(passed, fn {_run, run_events}, passed ->
      case List.last(run_events) do
        %{kind: :gate_opened} = gate -> MapSet.put(passed, {gate.run_id, gate.seq})
        _settled -> passed
      end
    end)
  end

  # The event before each held row `delivered` supersedes: with that row gone,
  # what follows may join the row or turn before it, so the feed's first event
  # gives -1, a rebuild.
  defp superseded(events_rev, n, delivered) do
    drawn = Enum.reject(delivered, &undrawn?/1)
    speakers = drawn |> Enum.map(&speaker/1) |> Enum.uniq()
    runs = drawn |> Enum.filter(&gate_event?/1) |> Enum.map(& &1.run_id) |> Enum.uniq()

    thinking =
      Enum.map(speakers, fn speaker ->
        latest(events_rev, &(not undrawn?(&1) and speaker(&1) == speaker), &thinking?/1)
      end)

    gates =
      Enum.map(runs, fn run_id ->
        latest(
          events_rev,
          &(gate_event?(&1) and &1.run_id == run_id),
          &(&1.kind == :gate_opened)
        )
      end)

    for i <- thinking ++ gates, is_integer(i), do: n - 2 - i
  end

  defp latest(events_rev, scope, passes?) do
    case events_rev |> Enum.with_index() |> Enum.find(fn {event, _i} -> scope.(event) end) do
      {event, i} -> if passes?.(event), do: i
      nil -> nil
    end
  end

  defp speaker(event),
    do: {event.run_id, Map.get(event, :stage_id), variant(Map.get(event, :payload) || %{})}

  defp gate_event?(event), do: event.kind in [:gate_opened, :gate_decided, :terminal]

  defp thinking?(%{kind: :harness_event, payload: payload}),
    do: field(payload, "subtype") == "thinking_tokens"

  defp thinking?(_event), do: false

  defp drawn_notice?(payload), do: field(payload, "subtype") in @noticed_subtypes

  defp segment(events) do
    {segmented, _state} =
      Enum.map_reduce(events, {%{}, MapSet.new()}, fn event, {ordinals, interrupted} ->
        step(event, segment_scope(event), ordinals, interrupted)
      end)

    segmented
  end

  defp step(event, nil, ordinals, interrupted), do: {{event, 0}, {ordinals, interrupted}}

  defp step(%{kind: :model_output} = event, scope, ordinals, interrupted) do
    ordinal = Map.get(ordinals, scope, 0)
    ordinal = if MapSet.member?(interrupted, scope), do: ordinal + 1, else: ordinal

    {{event, ordinal}, {Map.put(ordinals, scope, ordinal), MapSet.delete(interrupted, scope)}}
  end

  defp step(event, scope, ordinals, interrupted),
    do: {{event, 0}, {ordinals, MapSet.put(interrupted, scope)}}

  defp segment_scope(%{run_id: run_id, stage_id: stage_id, payload: payload})
       when is_map(payload) do
    case {stage_id, variant(payload)} do
      {nil, nil} -> nil
      {stage_id, variant} -> {run_id, stage_id, variant}
    end
  end

  defp segment_scope(_unscoped), do: nil

  defp prompt_row(text, run_id \\ "prompt")
  defp prompt_row(nil, _run_id), do: []
  defp prompt_row("", _run_id), do: []

  defp prompt_row(%{"text" => text} = payload, run_id) when is_binary(text) and text != "" do
    [%{kind: :person_prompt, run_id: run_id, seq: 0, stage_id: nil, payload: payload}]
  end

  defp prompt_row(%{}, _run_id), do: []

  defp prompt_row(text, run_id) when is_binary(text), do: prompt_row(%{"text" => text}, run_id)

  defp insertion_index(anchors, at) do
    Enum.count(anchors, fn
      nil -> true
      %DateTime{} = anchor -> DateTime.compare(anchor, at) != :gt
    end)
  end

  defp borrow_from_next(spine) do
    {filled, _next} =
      spine
      |> Enum.reverse()
      |> Enum.map_reduce(nil, fn row, next ->
        case row_time(row) do
          %DateTime{} = at -> {at, at}
          nil -> {if(Map.get(row, :kind) == :person_prompt, do: next, else: nil), next}
        end
      end)

    Enum.reverse(filled)
  end

  defp borrow_from_previous(times, seed) do
    {filled, _last} =
      Enum.map_reduce(times, seed, fn
        %DateTime{} = at, _last -> {at, at}
        nil, last -> {last, last}
      end)

    filled
  end

  defp clamp(times, seed) do
    {clamped, _high} =
      Enum.map_reduce(times, seed, fn
        nil, high ->
          {high, high}

        %DateTime{} = at, nil ->
          {at, at}

        %DateTime{} = at, %DateTime{} = high ->
          latest = if DateTime.compare(at, high) == :lt, do: high, else: at
          {latest, latest}
      end)

    clamped
  end

  defp row_time(row) do
    case Map.get(row, :occurred_at) do
      %DateTime{} = at -> at
      _absent -> nil
    end
  end

  defp floats(revisions, directives, panes) do
    replaced = replaced_revisions(revisions)

    Enum.flat_map(revisions, &revision_rows(&1, MapSet.member?(replaced, &1.id), panes)) ++
      Enum.map(directives, &{stamp(&1), float_rows(&1)})
  end

  defp revision_rows(revision, replaced?, panes) do
    run_id = "revision-" <> to_string(revision.id)
    request = request_rows(revision, run_id)
    outcome = status_rows(revision, run_id, replaced?, panes)

    case settled_at(revision) do
      %DateTime{} = settled -> [{stamp(revision), request}, {settled, outcome}]
      nil -> [{stamp(revision), request ++ outcome}]
    end
  end

  defp settled_at(%{state: state} = revision) when state in [:complete, :failed, :withdrawn] do
    asked = stamp(revision)

    settled =
      if state == :withdrawn,
        do: stamp(revision, :updated_at) || stamp(revision, :completed_at),
        else: stamp(revision, :completed_at)

    with %DateTime{} <- asked,
         %DateTime{} <- settled,
         true <- DateTime.compare(settled, asked) != :lt do
      settled
    else
      _unplaceable -> nil
    end
  end

  defp settled_at(_streaming), do: nil

  defp float_rows(%{kind: :send} = send), do: send_rows(send)

  defp float_rows(%{kind: :sending} = sending) do
    [
      %{
        kind: :person_prompt,
        run_id: "sending-#{sending.id}",
        seq: 0,
        stage_id: nil,
        payload: %{"text" => sending.text}
      }
    ]
  end

  defp float_rows(directive), do: directive_rows(directive)

  defp send_rows(send) do
    [
      %{
        kind: :person_prompt,
        run_id: "send-" <> to_string(send.id),
        seq: 0,
        stage_id: nil,
        payload: %{
          "text" => Enum.map_join(send.lines, "\n", & &1["text"]),
          "lines" => send.lines,
          "explicit" => Map.get(send, :explicit?, false)
        }
      }
    ]
  end

  defp part_of_send?(row), do: is_map(message(row)) and is_binary(message(row)[:send_id])

  defp stamp(record, field \\ :inserted_at) do
    case Map.get(record, field) do
      %DateTime{} = at -> at
      _absent -> nil
    end
  end

  defp request_rows(revision, run_id) do
    if part_of_send?(revision),
      do: [],
      else: [
        %{
          kind: :person_prompt,
          run_id: run_id,
          seq: 0,
          stage_id: nil,
          payload: %{"text" => revision.instruction, "message" => message(revision)}
        }
      ]
  end

  defp replaced_revisions(revisions) do
    finished =
      Enum.filter(
        revisions,
        &(Map.get(&1, :state) == :complete and is_integer(Map.get(&1, :ordinal)))
      )

    top =
      finished
      |> Enum.group_by(&Map.get(&1, :variant_id), & &1.ordinal)
      |> Map.new(fn {variant_id, ordinals} -> {variant_id, Enum.max(ordinals)} end)

    for revision <- finished,
        revision.ordinal < Map.fetch!(top, Map.get(revision, :variant_id)),
        into: MapSet.new(),
        do: revision.id
  end

  defp message(row), do: row |> Map.get(:__metadata__, %{}) |> Map.get(:message)

  defp status_rows(revision, run_id, replaced?, panes) do
    sentence = revision_sentence(revision, replaced?, panes)
    uncarried = {:revision_uncarried, Map.get(revision, :uncarried_edits)}

    said =
      [sentence, Ash.Resource.get_metadata(revision, :untouched), Panes.label(panes, uncarried)]
      |> Enum.filter(&is_binary/1)
      |> Enum.join(" ")

    [note(run_id, 1, said, revision_tone(revision), not_this(revision))]
  end

  defp note(run_id, seq, text, tone, actions) do
    %{
      kind: :platform_note,
      run_id: run_id,
      seq: seq,
      stage_id: nil,
      payload: %{"text" => text, "tone" => to_string(tone), "link" => nil, "actions" => actions}
    }
  end

  defp not_this(%{state: state, id: id}) when state in [:streaming, :complete],
    do: [
      %{
        "part" => "reading-not-this",
        "event" => "reading_not_this",
        "id" => to_string(id),
        "label" => gettext("Not this")
      }
    ]

  defp not_this(_settled), do: []

  defp revision_sentence(revision, replaced?, panes) do
    state = revision_state(revision)

    said =
      Panes.label(panes, {:revision, state, replaced? == true}) ||
        generic_revision(state, replaced? == true)

    if state == :failed, do: said <> failure_detail(revision, panes), else: said
  end

  defp revision_state(%{state: state}) when state in [:complete, :withdrawn, :failed], do: state
  defp revision_state(_still_streaming), do: :streaming

  defp generic_revision(:complete, true),
    do: gettext("The revision is done. A later revision shows instead.")

  defp generic_revision(:complete, false), do: gettext("The revision is done.")
  defp generic_revision(:withdrawn, _replaced), do: gettext("You took this back.")
  defp generic_revision(:failed, _replaced), do: gettext("The revision failed. Nothing changed.")
  defp generic_revision(:streaming, _replaced), do: gettext("Revising.")

  defp failure_detail(%{reason: %{} = reason}, panes) do
    case {Panes.label(panes, {:revision_failure, reason["subtype"]}), reason["detail"]} do
      {worded, _detail} when is_binary(worded) ->
        " " <> worded

      {_unworded, detail} when is_binary(detail) and detail != "" ->
        " " <> Wording.unbranded(detail)

      _no_detail ->
        ""
    end
  end

  defp failure_detail(_no_reason, _panes), do: ""

  defp revision_tone(%{state: :failed}), do: :refusal
  defp revision_tone(_streaming_or_complete), do: :outcome

  defp directive_rows(directive) do
    run_id = "directive-" <> to_string(directive.id)

    prompt = %{
      kind: :person_prompt,
      run_id: run_id,
      seq: 0,
      stage_id: nil,
      payload: %{"text" => directive.body, "message" => message(directive)}
    }

    progress = progress(directive)

    sent_on? =
      is_map(progress) and is_nil(Map.get(directive, :withdrawn_at)) and
        progress["withdrawn"] == true

    prompt = if part_of_send?(directive) or sent_on?, do: [], else: [prompt]

    case directive_sentence(directive) do
      _answered when is_map(progress) and not sent_on? ->
        prompt ++ answer_rows(directive, run_id, progress)

      nil ->
        prompt

      sentence ->
        prompt ++
          [
            %{
              kind: :platform_note,
              run_id: run_id,
              seq: 1,
              stage_id: nil,
              payload: %{
                "text" => sentence,
                "tone" => to_string(directive_tone(directive)),
                "link" => nil,
                "actions" => send_now(directive)
              }
            }
          ]
    end
  end

  defp progress(directive) do
    case message(directive) do
      %{progress: facts} when is_map(facts) -> facts
      _unanswered -> nil
    end
  end

  defp answer_rows(directive, run_id, _progress) do
    answer =
      (Map.get(message(directive), :answer) || [])
      |> Enum.with_index(1)
      |> Enum.map(fn {line, seq} ->
        put_in(note(run_id, seq, line.text, :outcome, []), [:payload, "target"], line.target)
      end)

    answer ++ answer_tail(directive, run_id, length(answer) + 1)
  end

  defp answer_tail(%{withdrawn_at: %DateTime{}} = directive, run_id, seq) do
    case message(directive) do
      %{fate: :answered} = message ->
        [
          note(
            run_id,
            seq,
            word(directive, :answered_here),
            :outcome,
            offer(directive, message)
          )
        ]

      _sent_on ->
        []
    end
  end

  defp answer_tail(directive, run_id, seq) do
    case directive_sentence(directive) do
      nil -> []
      sentence -> [note(run_id, seq, sentence, directive_tone(directive), [])]
    end
  end

  defp offer(directive, %{offer?: true}),
    do: [
      %{
        "part" => "send-anyway",
        "event" => "send_anyway",
        "id" => to_string(directive.message_id),
        "label" => word(directive, :send_anyway)
      }
    ]

  defp offer(_directive, _message), do: []

  defp send_now(%{delivered_at: nil, undelivered_at: nil, withdrawn_at: nil, run_id: run_id})
       when is_binary(run_id),
       do: [
         %{
           "part" => "send-now",
           "event" => "send_pending_now",
           "id" => run_id,
           "label" => gettext("Interrupt and send now")
         }
       ]

  defp send_now(_settled), do: []

  defp directive_sentence(%{undelivered_at: %DateTime{}}),
    do: gettext("The run ended before this message could be passed on.")

  defp directive_sentence(%{delivered_at: %DateTime{}}), do: nil
  defp directive_sentence(%{withdrawn_at: %DateTime{}}), do: nil

  defp directive_sentence(directive),
    do:
      gettext("%{role} gets this at its next opportunity.",
        role: String.capitalize(word(directive, :role), :default)
      )

  defp directive_tone(%{undelivered_at: %DateTime{}}), do: :refusal
  defp directive_tone(_pending_or_delivered), do: :outcome

  defp word(directive, key) do
    case directive |> Map.get(:__metadata__, %{}) |> Map.get(:words, %{}) |> Map.get(key) do
      nil -> "the #{directive.role}"
      word -> word
    end
  end

  defp note_row(note) do
    %{
      kind: :platform_note,
      run_id: "note",
      seq: note.at,
      stage_id: nil,
      occurred_at: Map.get(note, :occurred_at),
      payload: %{
        "text" => note.text,
        "tone" => to_string(note.tone),
        "link" => Map.get(note, :link),
        "actions" => Map.get(note, :actions, [])
      }
    }
  end

  @lifecycle_kinds ~w(
    stage_started stage_finished handoff self_check verification_attempt
    gate_opened gate_decided harness_event terminal
  )a

  defp foldable?(%{kind: :check_judged, payload: payload}),
    do: is_map(payload) and (payload["verdict"] || payload[:verdict]) in ["passed", :passed]

  defp foldable?(row), do: row.kind in @lifecycle_kinds and is_nil(cause(row))

  defp group([single]), do: [single]

  defp group([first | _rest] = events) do
    [
      %{
        kind: :progress_group,
        run_id: first.run_id,
        seq: first.seq,
        stage_id: first.stage_id,
        payload: group_payload(first),
        events: events
      }
    ]
  end

  defp group_payload(first) do
    case designer(first) do
      nil -> %{}
      name -> %{"designer" => name}
    end
  end

  defp groupable_tool?(%{kind: :tool_call, payload: payload}),
    do: not Wording.narration?(field(payload, "name"))

  defp groupable_tool?(_row), do: false

  defp tool_group([single]), do: [single]

  defp tool_group([first | _rest] = events) do
    [
      %{
        kind: :tool_group,
        run_id: first.run_id,
        seq: first.seq,
        stage_id: Map.get(first, :stage_id),
        payload: %{},
        events: events
      }
    ]
  end

  defp name_change(%{author: "model"} = turn, previous) do
    speaker = {turn.role, Map.get(turn, :designer)}
    shown = if speaker == previous, do: nil, else: role_label(turn)
    {Map.put(turn, :role_label, shown), speaker}
  end

  defp name_change(turn, previous), do: {Map.put(turn, :role_label, nil), previous}

  defp role_label(%{designer: designer}) when is_binary(designer), do: designer
  defp role_label(%{role: nil} = turn), do: turn.label
  defp role_label(%{role: role}), do: LagrangeWeb.Shell.Vocabulary.label(Role, role)

  defp designer(%{kind: kind, payload: payload}) when is_map(payload) do
    with true <- kind in [:harness_event, :progress_group] or authored_by(kind) == "model",
         name when is_binary(name) and name != "" <- field(payload, "designer") do
      name
    else
      _not_a_designer -> nil
    end
  end

  defp designer(_row), do: nil

  defp attribution("person"), do: gettext("You")
  defp attribution("model"), do: gettext("Agent")
  defp attribution(_platform), do: gettext("Run")

  @arriving :__arriving_view__

  @doc false
  def arriving_key, do: @arriving

  defp collect({event, segment}, merged) do
    case merge_key(event, segment) do
      nil ->
        merged

      key ->
        arrived = keyed(event.payload)
        Map.update(merged, key, seed(event.kind, arrived), &combine(event.kind, &1, arrived))
    end
  end

  defp seed(:model_output, arrived) do
    if streaming?(arrived), do: accumulate(arrived, text(arrived)), else: arrived
  end

  defp seed(_kind, arrived), do: arrived

  defp combine(:model_output, drawn, arrived) do
    cond do
      not streaming?(drawn) -> drawn
      not streaming?(arrived) -> arrived
      true -> accumulate(drawn, text(drawn) <> blocks_apart(drawn, arrived) <> text(arrived))
    end
  end

  defp combine(_kind, drawn, arrived), do: Map.merge(drawn, arrived)

  defp blocks_apart(drawn, arrived) do
    drawn_text = text(drawn)

    if Map.get(arrived, "opens") == true and drawn_text != "" do
      newlines = trailing_newlines(drawn_text) + leading_newlines(text(arrived))
      String.duplicate("\n", max(0, 2 - newlines))
    else
      ""
    end
  end

  defp trailing_newlines(text), do: byte_size(text) - byte_size(String.trim_trailing(text, "\n"))
  defp leading_newlines(text), do: byte_size(text) - byte_size(String.trim_leading(text, "\n"))

  defp accumulate(drawn, text) do
    drawn
    |> Map.put("text", text)
    |> Map.put(@arriving, arriving_view(text, Map.get(drawn, @arriving)))
  end

  @doc false
  def streaming?(payload) when is_map(payload), do: Map.get(payload, "streaming") == true
  @doc false
  def streaming?(_payload), do: false

  defp text(payload) do
    case field(payload, "text") do
      text when is_binary(text) -> text
      _absent -> ""
    end
  end

  defp place({event, segment}, {rows, drawn}, merged) do
    case merge_key(event, segment) do
      nil ->
        {[event | rows], drawn}

      key ->
        if MapSet.member?(drawn, key) do
          {rows, drawn}
        else
          {[%{event | payload: Map.fetch!(merged, key)} | rows], MapSet.put(drawn, key)}
        end
    end
  end

  defp merge_key(%{kind: :tool_call, run_id: run_id, payload: payload}, _segment) do
    case field(payload, "tool_use_id") do
      id when is_binary(id) and id != "" -> {run_id, variant(payload), id}
      _unkeyed -> nil
    end
  end

  defp merge_key(
         %{kind: :model_output, run_id: run_id, stage_id: stage_id, payload: payload},
         segment
       )
       when is_map(payload) do
    variant = variant(payload)

    cond do
      match?(parent when is_binary(parent) and parent != "", field(payload, "parent_tool_use_id")) ->
        nil

      is_nil(stage_id) and is_nil(variant) ->
        nil

      true ->
        {run_id, stage_id, phase(payload), block(payload), variant, segment}
    end
  end

  defp merge_key(%{kind: :plan, run_id: run_id, stage_id: stage_id}, _segment)
       when not is_nil(stage_id),
       do: {:plan, run_id, stage_id}

  defp merge_key(_unkeyed, _segment), do: nil

  @default_phase "execute"
  @default_block "text"

  defp phase(payload) do
    case field(payload, "phase") do
      phase when is_binary(phase) and phase != "" -> phase
      _absent -> @default_phase
    end
  end

  defp variant(payload) do
    case field(payload, "variant_id") do
      id when is_binary(id) and id != "" -> id
      _absent -> nil
    end
  end

  defp block(payload) do
    case field(payload, "block") do
      block when is_binary(block) and block != "" -> block
      _absent -> @default_block
    end
  end

  defp keyed(payload) when is_map(payload) and not is_struct(payload) do
    Map.new(payload, fn {key, value} -> {to_string(key), value} end)
  end

  defp keyed(payload), do: payload

  @doc false
  def arriving_view(text, previous) do
    with true <- json_shaped?(text),
         {:ok, repaired} <- PartialJson.complete(text),
         {:ok, decoded} <- Jason.decode(repaired),
         true <- readable?(decoded),
         true <- covers?(previous, decoded) do
      decoded
    else
      _unreadable_or_regression -> previous
    end
  end

  defp readable?(decoded) when is_map(decoded), do: map_size(decoded) > 0
  defp readable?(decoded) when is_list(decoded), do: Enum.any?(decoded, &readable?/1)
  defp readable?(_scalar), do: true

  defp covers?(nil, _new), do: true

  defp covers?(old, new) when is_map(old) and is_map(new) do
    Enum.all?(old, fn {key, value} ->
      Map.has_key?(new, key) and covers?(value, Map.fetch!(new, key))
    end)
  end

  defp covers?(old, new) when is_list(old) and is_list(new) do
    length(old) <= length(new) and
      old |> Enum.zip(new) |> Enum.all?(fn {was, now} -> covers?(was, now) end)
  end

  defp covers?(old, new) when is_binary(old) and is_binary(new),
    do: String.starts_with?(new, old)

  defp covers?(old, new), do: old == new

  @doc false
  def json_shaped?(text) do
    text
    |> PartialJson.strip_fence()
    |> String.trim_leading()
    |> case do
      "{" <> _rest -> true
      "[" <> _rest -> true
      _prose -> false
    end
  end

  @doc false
  def authored_by(:person_prompt), do: "person"
  def authored_by(:model_output), do: "model"
  def authored_by(:tool_call), do: "model"
  def authored_by(:tool_group), do: "model"
  def authored_by(_platform), do: "platform"

  @detail_key "detail"
  @cause_key "reason"

  @detail_limit 320

  @doc false
  def cause(%{payload: payload}) do
    with detail when is_map(detail) <- field(payload, @detail_key),
         reason when not is_nil(reason) <- field(detail, @cause_key) do
      reason |> Wording.cause_sentence() |> cut(@detail_limit) |> blank_to_nil()
    else
      _absent -> variant_cause(payload)
    end
  end

  def cause(_event), do: nil

  defp variant_cause(payload) do
    with "variant_ended" <- field(payload, "subtype"),
         "failed" <- field(payload, "outcome"),
         reason when not is_nil(reason) <- field(payload, @cause_key) do
      reason |> Wording.cause_sentence() |> cut(@detail_limit) |> blank_to_nil()
    else
      _no_cause -> nil
    end
  end

  defp blank_to_nil(""), do: nil
  defp blank_to_nil(text), do: text

  @doc false
  def field(payload, key) when is_map(payload) do
    case Map.fetch(payload, key) do
      {:ok, value} -> value
      :error -> Map.get(payload, String.to_existing_atom(key))
    end
  rescue
    ArgumentError -> nil
  end

  def field(_payload, _key), do: nil

  @doc false
  def detail(value), do: cut(value, @detail_limit)

  @doc false
  def cut(nil, _limit), do: ""
  def cut(value, limit) when is_binary(value), do: String.slice(value, 0, limit)
  def cut(value, limit), do: value |> inspect() |> String.slice(0, limit)
end
