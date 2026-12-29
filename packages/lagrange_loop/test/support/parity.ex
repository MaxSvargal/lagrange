defmodule Lagrange.Loop.Parity do
  @moduledoc """
  The parity check's comparator (`coding-loop/FR-142`, design D3): it
  reads one run's records, normalises only the host fields of a closed
  list, and names the first record and field where two hosts differ.

  A record is `{kind, fields}`; `fields` is a keyword list in the order
  the comparator reads it. A record kind outside `@kinds`, or a host field
  outside `@host_fields`, fails the check.
  """

  alias Lagrange.Loop.{Git, Status}

  # The closed list of host fields (coding-loop/FR-142).
  @host_fields [
    :paths,
    :name,
    :unit,
    :timestamps,
    :durations,
    :pids,
    :db_ids,
    :git_identity,
    :driver
  ]

  # The record kinds of design D3, and the prompt bytes the stub agent
  # CLI read (coding-loop/FR-143/S3). The verdict record and the review
  # note have no writer in the runner yet; their kinds are known so the
  # records join the check when the runner writes them.
  @kinds [:event, :commit, :status, :prompt, :verdict, :review_note, :inbox, :staging_tag]

  @timestamps ["inserted_at", "updated_at", "at", "started_at", "ended_at", "closed_at"]

  @iso8601 ~r/\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?Z/

  @uuid ~r/\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b/

  @doc "The closed host field list."
  def host_fields, do: @host_fields

  @doc """
  The records of `loop` in the checkout `root` on `base`: every run event
  in order, every commit on the base and on the run's branches that are
  still there, the staging tags, the inbox items with their addressees,
  `status --json` under `profile`, and the replayed `prompts`.
  """
  def records(root, loop, profile, prompts, base \\ "main") do
    events =
      for e <- events(loop),
          do: {:event, [kind: e.kind, change: e.change, task: e.task, data: e.data]}

    branches = for b <- loop_branches(events), Git.commit(root, b), do: "#{base}..#{b}"
    commits = for ref <- [base | branches], commit <- commits(root, ref), do: {:commit, commit}

    status =
      {:status,
       root
       |> Status.json(profile)
       |> Enum.map(fn {k, v} -> {String.to_atom(k), v} end)
       |> Enum.sort()}

    prompts = for p <- prompts, do: {:prompt, [bytes: p]}
    events ++ commits ++ staging_tags(root) ++ inbox(root) ++ [status] ++ prompts
  end

  @doc """
  Compares two hosts' records after normalising `host_fields` (default
  the closed list) with each host's `%{root:, checkout:}`: `:ok`, or
  `{:error, text}` naming the first record and field that differ.
  """
  def compare({a, host_a}, {b, host_b}, host_fields \\ @host_fields) do
    with :ok <- closed(host_fields),
         :ok <- known(a ++ b) do
      first_difference(
        normalise(a, host_a, host_fields),
        normalise(b, host_b, host_fields),
        0
      )
    end
  end

  defp closed(fields) do
    case fields -- @host_fields do
      [] ->
        :ok

      outside ->
        {:error,
         "the host field list holds #{Enum.map_join(outside, ", ", &"`#{&1}`")}, outside the closed list " <>
           inspect(@host_fields)}
    end
  end

  defp known(records) do
    case Enum.find(records, fn {kind, _} -> kind not in @kinds end) do
      nil -> :ok
      {kind, _} -> {:error, "the record kind #{inspect(kind)} is unknown to the parity check"}
    end
  end

  defp first_difference([], [], _i), do: :ok

  defp first_difference([ra | _], [], i),
    do: {:error, "record #{i} (#{label(ra)}) is missing on the second host"}

  defp first_difference([], [rb | _], i),
    do: {:error, "record #{i} (#{label(rb)}) is missing on the first host"}

  defp first_difference([{ka, fa} = ra | rest_a], [{kb, fb} | rest_b], i) do
    cond do
      ka != kb ->
        {:error, "record #{i} is #{label(ra)} on the first host and a #{kb} on the second"}

      fa == fb ->
        first_difference(rest_a, rest_b, i + 1)

      true ->
        {field, va, vb} = field_difference(fa, fb)

        {:error,
         "record #{i} (#{label(ra)}) differs in field `#{field}`: #{inspect(va, limit: 8)} on the first host, " <>
           "#{inspect(vb, limit: 8)} on the second"}
    end
  end

  defp label({:event, fields}), do: "run event `#{fields[:kind]}`"
  defp label({:commit, fields}), do: "commit `#{fields[:subject]}`"
  defp label({kind, _}), do: "#{kind} record"

  defp field_difference(fa, fb) do
    keys = Enum.uniq(Keyword.keys(fa) ++ Keyword.keys(fb))
    key = Enum.find(keys, &(fa[&1] != fb[&1]))
    {path, va, vb} = inner(fa[key], fb[key])
    {Enum.join([key | path], "."), va, vb}
  end

  defp inner(%{} = a, %{} = b) do
    key =
      (Map.keys(a) ++ Map.keys(b)) |> Enum.uniq() |> Enum.sort() |> Enum.find(&(a[&1] != b[&1]))

    {path, va, vb} = inner(a[key], b[key])
    {[key | path], va, vb}
  end

  defp inner(a, b), do: {[], a, b}

  # Normalising

  defp normalise(records, host, fields) do
    ids = ids(records)
    shas = commit_shas(records)
    Enum.map(records, fn {kind, f} -> {kind, value(f, host, fields, ids, shas)} end)
  end

  defp value(%{} = map, host, fields, ids, shas) do
    profile? = Map.has_key?(map, "service") and Map.has_key?(map, "budgets")
    Map.new(map, fn {k, v} -> {k, field(k, v, profile?, host, fields, ids, shas)} end)
  end

  defp value(list, host, fields, ids, shas) when is_list(list) do
    Enum.map(list, fn
      {k, v} when is_atom(k) -> {k, field(k, v, false, host, fields, ids, shas)}
      v -> value(v, host, fields, ids, shas)
    end)
  end

  defp value(text, host, fields, ids, shas) when is_binary(text) do
    text
    |> then(&if(:paths in fields, do: paths(&1, host), else: &1))
    |> then(&if(:timestamps in fields, do: Regex.replace(@iso8601, &1, "<timestamp>"), else: &1))
    |> then(&if(:db_ids in fields, do: replace(&1, ids), else: &1))
    |> then(&if(:git_identity in fields, do: replace(&1, shas), else: &1))
  end

  defp value(other, _host, _fields, _ids, _shas), do: other

  defp field(key, v, profile?, host, fields, ids, shas) do
    case class(to_string(key), profile?) do
      nil -> value(v, host, fields, ids, shas)
      class -> if class in fields, do: "<#{class}>", else: value(v, host, fields, ids, shas)
    end
  end

  # The host field class a key belongs to, by its name; `name` is a host
  # field only in the status record's profile block, where `service`, the
  # manager the unit is written for, counts with the unit's name.
  defp class(key, profile?) do
    cond do
      key == "name" and profile? -> :name
      key == "unit" or (key == "service" and profile?) -> :unit
      key in @timestamps -> :timestamps
      String.ends_with?(key, "_ms") -> :durations
      key in ["pid", "os_pid"] -> :pids
      key in ["id", "seq", "loop", "loop_id", "task_run_id"] -> :db_ids
      key in ["author", "committer", "author_date", "committer_date"] -> :git_identity
      key == "driver" -> :driver
      true -> nil
    end
  end

  defp paths(text, host) do
    text
    |> String.replace(host.root, "<root>")
    |> String.replace(host.checkout, "<checkout>")
  end

  # Every database id the records hold, in order of first appearance, with
  # the 8-character prefix branch names and run directories use.
  defp ids(records) do
    records
    |> strings()
    |> Enum.flat_map(&Regex.scan(@uuid, &1))
    |> List.flatten()
    |> Enum.uniq()
    |> Enum.with_index(1)
    |> Enum.flat_map(fn {id, n} -> [{id, "<id:#{n}>"}, {String.slice(id, 0, 8), "<id:#{n}>"}] end)
  end

  # Commit ids hash their author and committer dates, so each is named by
  # its place in the records, whole or in the 12-character form the inbox
  # digest's reason uses.
  defp commit_shas(records) do
    for({:commit, f} <- records, do: f[:sha])
    |> Enum.with_index(1)
    |> Enum.flat_map(fn {sha, n} ->
      [{sha, "<commit:#{n}>"}, {String.slice(sha, 0, 12), "<commit:#{n}>"}]
    end)
  end

  defp replace(text, pairs),
    do: Enum.reduce(pairs, text, fn {from, to}, t -> String.replace(t, from, to) end)

  defp strings(%{} = map), do: Enum.flat_map(map, fn {k, v} -> strings(k) ++ strings(v) end)
  defp strings({k, v}), do: strings(k) ++ strings(v)
  defp strings(list) when is_list(list), do: Enum.flat_map(list, &strings/1)
  defp strings(text) when is_binary(text), do: [text]
  defp strings({_, _, _} = t), do: t |> Tuple.to_list() |> strings()
  defp strings(_), do: []

  # Reading records

  defp events(loop) do
    Lagrange.Loop.Store.Event
    |> Ash.Query.for_read(:of_loop, %{loop_id: loop.id})
    |> Ash.read!()
  end

  # The inbox items of the checkout (coding-loop/FR-054), each with its
  # addressee, in an order no database id or commit id decides.
  defp inbox(root) do
    root
    |> Lagrange.Loop.Inbox.items()
    |> Enum.map(fn i ->
      [
        kind: i.kind,
        addressee: i.addressee,
        change: i.change,
        task: i.task,
        reason: i.reason,
        evidence: i.evidence,
        key: i.key,
        data: i.data,
        closed_at: i.closed_at
      ]
    end)
    |> Enum.sort_by(&{&1[:kind], &1[:change], &1[:task], &1[:reason]})
    |> Enum.map(&{:inbox, &1})
  end

  # The annotated tags of the staging deploys (coding-loop/FR-045).
  defp staging_tags(root) do
    format = "--format=%(refname:short)%1f%(*objectname)%1f%(contents)%00"

    root
    |> Git.run!(["for-each-ref", format, "refs/tags/staging-*"])
    |> String.split(<<0>>)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.map(fn entry ->
      [name, commit, message] = String.split(entry, <<0x1F>>)
      {:staging_tag, [name: name, commit: commit, message: message]}
    end)
  end

  defp loop_branches(events) do
    for {:event, f} <- events,
        f[:kind] == "loop_started",
        {_c, b} <- f[:data]["branches"] || %{},
        do: b
  end

  # In graph order: commits made in the same second on one host and not on
  # the other would otherwise swap places under a merge.
  defp commits(root, ref) do
    root
    |> Git.run!([
      "log",
      "--topo-order",
      "--reverse",
      "-z",
      "--format=%H%x1f%T%x1f%s%x1f%b%x1f%(trailers:only)",
      ref
    ])
    |> String.split(<<0>>, trim: true)
    |> Enum.map(fn entry ->
      [sha, tree, subject, body, trailers] = String.split(entry, <<0x1F>>)
      [subject: subject, body: body, trailers: trailers, tree: tree, sha: sha]
    end)
  end
end
