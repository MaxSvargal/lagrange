defmodule Lagrange.Loop.Orchestrator do
  @moduledoc """
  The orchestrator's ledger and brief (`coding-loop/FR-196`): `put/5`,
  `done/4` and `list/2` over `Lagrange.Loop.Store.LedgerEntry`, each write
  under the person, surface and session that made it (`coding-loop/FR-197`),
  and `brief/2`, the one picture every client reads.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Config, Git}
  alias Lagrange.Loop.Store.{Event, Hold, Item, LedgerEntry, LedgerRule, Loop, Subject, TaskRun}

  @subjects ["lanes", "limits", "priority"]
  @decisions 10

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
  `:surface` (default `cli`), `:session` (default `LAGRANGE_SESSION_ID`).
  """
  @spec put(Path.t(), String.t(), String.t(), String.t(), keyword()) ::
          {:ok, struct()} | {:error, String.t()}
  def put(root, kind, key, text, opts \\ []) do
    by = by(opts)

    result =
      case entry(root, kind, key) do
        nil ->
          state =
            Keyword.get_lazy(opts, :state, fn -> List.first(LedgerRule.states()[kind] || []) end)

          LedgerEntry
          |> Ash.Changeset.for_create(
            :write,
            Map.merge(by, %{
              repo_root: root,
              kind: kind,
              key: key,
              state: state,
              text: text,
              data: Keyword.get(opts, :data, %{})
            })
          )
          |> Ash.create()

        entry ->
          attrs =
            by
            |> Map.put(:text, text)
            |> Map.put(:state, Keyword.get(opts, :state, entry.state))
            |> Map.put(:data, Keyword.get(opts, :data, entry.data))

          entry |> Ash.Changeset.for_update(:revise, attrs) |> Ash.update()
      end

    recorded(root, result, by, "put")
  end

  @doc "Moves the `kind` entry `key` of `root` to its kind's closing state, with the options of `put/5`."
  @spec done(Path.t(), String.t(), String.t(), keyword()) ::
          {:ok, struct()} | {:error, String.t()}
  def done(root, kind, key, opts \\ []) do
    closing = %{"lane" => "landed", "merge" => "landed", "plan" => "done"}

    case entry(root, kind, key) do
      nil ->
        {:error, "no #{kind} entry #{key} in the ledger"}

      entry ->
        state = Map.get(closing, kind)
        put(root, kind, key, entry.text, Keyword.merge(opts, state: state, data: entry.data))
    end
  end

  @doc "The ledger of `root` oldest first, narrowed by `:kind` and `:person`."
  @spec list(Path.t(), keyword()) :: [struct()]
  def list(root, opts \\ []) do
    query = Ash.Query.for_read(LedgerEntry, :in_repo, %{repo_root: root})
    query = if k = opts[:kind], do: Ash.Query.filter(query, kind == ^k), else: query
    query = if p = opts[:person], do: Ash.Query.filter(query, person == ^p), else: query
    Ash.read!(query)
  end

  @doc "One ledger entry as a line: kind, key, state, rev, person and text."
  @spec line(struct()) :: String.t()
  def line(entry) do
    state = if entry.state, do: " #{entry.state}", else: ""
    "#{entry.kind} #{entry.key}#{state} rev #{entry.rev} by #{entry.person}: #{entry.text}"
  end

  @doc """
  The brief of `root` (`coding-loop/FR-196`): `%{body:, hash:, text:}`,
  where `body` is a pure function of the loop database and the base ref
  and `text` is the body, its `state-hash:` line and what follows it.
  Options: `:base` (default the gatehouse base).
  """
  @spec brief(Path.t(), keyword()) :: %{body: String.t(), hash: String.t(), text: String.t()}
  def brief(root, opts \\ []) do
    base = opts[:base] || Gatehouse.Base.ref(root)
    sha = Git.commit(root, base) || ""
    config = base_config(root, sha)

    body =
      [
        header(root, base, sha, config),
        section("loops", loops(root)),
        section("lanes", open_entries(root, "lane")),
        section("merge queue", open_entries(root, "merge")),
        section("waiting", waiting(root)),
        section("holds and budget", holds(root) ++ [budget(config)]),
        section("plan", open_entries(root, "plan")),
        section("decisions", decisions(root))
      ]
      |> Enum.join("\n")

    hash = hash(body)
    %{body: body, hash: hash, text: body <> "state-hash: #{hash}\n"}
  end

  defp header(root, base, sha, config) do
    settings = settings(config)

    revs =
      Subject
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.read!()
      |> Map.new(&{&1.subject, &1.rev})

    rev = Enum.map_join(@subjects, ", ", &"#{&1} #{Map.get(revs, &1, 0)}")

    """
    brief of #{Path.basename(root)} on #{base} #{String.slice(sha, 0, 12)}
    settings #{String.slice(hash(settings), 0, 12)}: #{settings}
    rev: #{rev}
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
        "batch_tasks #{config[:batch_tasks]}",
        "lanes #{inspect(config[:lanes])}",
        "staging #{get_in(config, [:staging, :host]) || "none"}"
      ],
      "; "
    )
  end

  defp section(title, []), do: "#{title}:\n  (none)\n"
  defp section(title, rows), do: "#{title}:\n" <> Enum.map_join(rows, "", &"  #{&1}\n")

  defp loops(root) do
    runs =
      TaskRun
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(state in [:running, :waiting])
      |> Ash.Query.sort(inserted_at: :asc, id: :asc)
      |> Ash.read!()
      |> Enum.group_by(& &1.loop_id)

    Loop
    |> Ash.Query.for_read(:live, %{repo_root: root})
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

  defp decisions(root) do
    root
    |> sorted("decision", [])
    |> Enum.take(-@decisions)
    |> Enum.map(&"#{line(&1)} (at #{at(&1.inserted_at)})")
  end

  # Oldest first by stored time, then key: two entries of one instant keep
  # one order in every run.
  defp sorted(root, kind, closed) do
    LedgerEntry
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == ^kind and (is_nil(state) or state not in ^closed))
    |> Ash.Query.sort(inserted_at: :asc, key: :asc)
    |> Ash.read!()
  end

  defp waiting(root) do
    asks =
      for run <-
            TaskRun
            |> Ash.Query.for_read(:in_repo, %{repo_root: root})
            |> Ash.Query.filter(state == :waiting)
            |> Ash.read!(),
          do:
            {run.inserted_at, run.id,
             "orchestrator ask #{run.change} #{run.task} since #{at(run.inserted_at)}: #{run.ask} (mix lagrange.loop log #{short(run.loop_id)})"}

    items =
      for item <-
            Item
            |> Ash.Query.for_read(:in_repo, %{repo_root: root})
            |> Ash.Query.filter(kind not in ["notice", "digest"])
            |> Ash.read!() do
        at = Enum.join(Enum.reject([item.change, item.task], &is_nil/1), " ")
        recommended = if r = item.data["recommended"], do: "; recommended: #{r}", else: ""
        evidence = if item.evidence, do: " (#{item.evidence})", else: ""

        {item.inserted_at, item.id,
         "#{item.addressee} #{item.kind} #{at} since #{at(item.inserted_at)}: #{item.reason}#{recommended}#{evidence}"}
      end

    (asks ++ items)
    |> Enum.sort_by(fn {time, id, _} -> {DateTime.to_unix(time, :microsecond), id} end)
    |> Enum.map(&elem(&1, 2))
  end

  defp holds(root) do
    Hold
    |> Ash.Query.for_read(:active)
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

  defp by(opts) do
    %{
      person: Keyword.get_lazy(opts, :person, &person/0),
      surface: Keyword.get(opts, :surface, "cli"),
      session: Keyword.get_lazy(opts, :session, fn -> Lagrange.Env.get("LAGRANGE_SESSION_ID") end)
    }
  end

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
  defp reason(error), do: Exception.message(error)
end
