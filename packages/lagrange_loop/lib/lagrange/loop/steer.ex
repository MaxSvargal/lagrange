defmodule Lagrange.Loop.Steer do
  @moduledoc """
  Steering with a version (`coding-loop/FR-207`). Each steerable subject
  of a repository, the `priority` order (the open changes that carry a
  priority, in that order) and the `limits`, has a `rev` in
  `Lagrange.Loop.Store.Subject`; a ledger entry carries its own.

  A command carries the `rev` it read and applies only while the subject
  is still there. Its effect runs outside any database transaction, then
  one update filtered on that `rev` records it (`coding-loop/FR-799`), so
  of two clients that read the same `rev` exactly one applies. The other
  is refused as `stale` with the subject's current `rev`, value, person
  and time, and one `steer_stale` event. A repeat by the same person of
  the command that set the current value, one `rev` behind, answers
  `already applied`. A command from the MCP server (`surface: "mcp"`) or
  with `by: :orchestrator` must carry a `rev`; a person at a terminal may
  omit it and acts on the current one.
  """
  @moduledoc tier: :internal

  import Ash.Expr, only: [expr: 1]

  alias Gatehouse.OpenSpec.Metadata
  alias Lagrange.Loop.{Git, Limits, Orchestrator, Priority}
  alias Lagrange.Loop.Store.{Event, Subject}

  @subjects ["limits", "priority"]

  @type outcome :: {:ok, :applied | :already_applied, struct()} | {:error, String.t()}

  @doc "The steerable subjects of a repository, as `brief` and `status` print their `rev`."
  @spec subjects() :: [String.t()]
  def subjects, do: @subjects

  @doc """
  The `rev` of each subject of `root` that a command must carry, 0 for one
  never steered: for a `priority` row that differs from the base's order,
  the `rev` its reconcile will give it (`coding-loop/FR-800`).
  """
  @spec revs(Path.t()) :: [{String.t(), non_neg_integer()}]
  def revs(root) do
    stored =
      Subject
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.read!()
      |> Map.new(&{&1.subject, &1})

    Enum.map(@subjects, fn subject ->
      case stored[subject] do
        nil -> {subject, 0}
        row -> {subject, if(drifted?(root, row), do: row.rev + 1, else: row.rev)}
      end
    end)
  end

  defp drifted?(root, %Subject{subject: "priority", value: value}) when value != nil do
    case Git.commit(root, Gatehouse.Base.ref(root)) do
      nil -> false
      tip -> order_at(root, tip) != value
    end
  end

  defp drifted?(_root, _row), do: false

  @doc """
  `:ok` unless `command` must carry a `rev` and `opts` has none: a command
  from the MCP server (`surface: "mcp"`) or by the orchestrator (`by:`
  `:orchestrator` or `"orchestrator"`). `rev: :current` is an internal
  write that acts on the current `rev`.
  """
  @spec required(String.t(), keyword()) :: :ok | {:error, String.t()}
  def required(command, opts) do
    if opts[:rev] == nil and (orchestrator?(opts) or opts[:surface] == "mcp") do
      {:error,
       "#{command}: no rev: a command from a chat or with --by orchestrator carries the rev it read; read it in brief or status and send it again with --rev N"}
    else
      :ok
    end
  end

  @doc """
  Sets the priority of `change` in the checkout `root` to `value` through
  `Lagrange.Loop.Priority.set/4`, as a steer of the `priority` order.
  Options: `:rev`, `:by`, `:actor`, and `:person`, `:surface`, `:session`
  as `Lagrange.Loop.Orchestrator.by/1` takes them; `:record`, the function
  that applies the record's changeset (default `Ash.update/1`).
  """
  @spec priority(Path.t(), String.t(), non_neg_integer() | :none, keyword()) :: outcome()
  def priority(root, change, value, opts \\ []),
    do: priorities(root, [{change, value}], opts)

  @doc """
  Sets the priority of each `{change, value}` of `pairs` as `priority/4`
  does, as one steer of the `priority` order and one commit
  (`coding-loop/FR-2254`).
  """
  @spec priorities(Path.t(), [{String.t(), non_neg_integer() | :none}], keyword()) :: outcome()
  def priorities(root, pairs, opts \\ []) do
    by = if orchestrator?(opts), do: :orchestrator, else: :person
    base = Gatehouse.Base.ref(root)

    with :ok <- required("priority", opts),
         {:ok, tip} <- reconcile(root, base, opts) do
      prepare_opts = Keyword.take(opts, [:actor]) ++ [by: by, base: base, tip: tip]

      steer(root, "priority", order_at(root, tip, Map.new(pairs)), opts, %{
        prepare: fn -> Priority.prepare_all(root, pairs, prepare_opts) end,
        finish: &publish(root, base, &1, opts)
      })
    end
  end

  # A refused publish leaves the row at an order the base lacks: it is
  # reconciled at once, so the refusal names the `rev` a retry carries.
  defp publish(root, base, prepared, opts) do
    with {:error, reason} <- Priority.publish(prepared) do
      _ = reconcile(root, base, opts)
      row = current!(root, "priority")

      {:error,
       "#{reason}; priority is back at rev #{row.rev}, #{row.value || "unset"}; " <>
         "send it again with --rev #{row.rev}"}
    end
  end

  # `coding-loop/FR-800`: the base's file is the truth. A row whose value
  # differs from the base's order is recorded at the base's order first,
  # with one `steer_reconciled` event; a row never set keeps its `rev`.
  defp reconcile(root, base, opts) do
    case Git.commit(root, base) do
      nil ->
        {:error, "priority: the base #{base} names no commit"}

      tip ->
        row = current!(root, "priority")
        truth = order_at(root, tip)

        if row.value != nil and row.value != truth do
          with {:ok, _} <- record(row, row.rev, truth, "base", opts) do
            Ash.create!(
              Event,
              %{
                repo_root: root,
                kind: "steer_reconciled",
                data: %{
                  "subject" => "priority",
                  "old" => row.value,
                  "new" => truth,
                  "commit" => tip
                }
              },
              action: :record
            )
          end
        end

        {:ok, tip}
    end
  end

  @doc "Sets the machine's limit of turns at once to `turns` (`nil` unsets it), as a steer of `limits`."
  @spec limits(Path.t(), pos_integer() | nil, keyword()) :: outcome()
  def limits(root, turns, opts \\ []) do
    steer(root, "limits", "turns #{turns || "none"}", opts, %{
      prepare: fn -> {:ok, {:turns, turns}} end,
      finish: fn {:turns, turns} -> {:ok, Limits.set_turns(turns)} end
    })
  end

  @doc """
  The `priority` order of the checkout `root`: each open change that
  carries a priority, lowest first, then by name, as `name N` joined by
  commas, or `none`. `overrides` maps a change to the value a command
  would give it (`:none` removes it).
  """
  @spec order(Path.t(), %{optional(String.t()) => non_neg_integer() | :none}) :: String.t()
  def order(root, overrides \\ %{}) do
    changes = Path.join([root, "openspec", "changes"])

    stored =
      for path <- Path.wildcard(Path.join(changes, "*/.openspec.yaml"), match_dot: true),
          name = path |> Path.dirname() |> Path.basename(),
          name != "archive",
          {:ok, meta} <- [Metadata.parse(File.read!(path))],
          {n, ""} <- [Integer.parse(Metadata.text(meta, "priority") || "")],
          into: %{},
          do: {name, n}

    render(stored, overrides)
  end

  @doc """
  The `priority` order as `order/2` gives it, read from the metadata of
  `commit` in `root`'s repository rather than from the working tree.
  """
  @spec order_at(Path.t(), String.t(), %{optional(String.t()) => non_neg_integer() | :none}) ::
          String.t()
  def order_at(root, commit, overrides \\ %{}) do
    lines =
      case Git.run(root, ["grep", "-e", "^priority:", commit, "--", "openspec/changes"]) do
        {:ok, out} -> String.split(out, "\n", trim: true)
        {:error, _} -> []
      end

    stored =
      for line <- lines,
          [_commit, path, text] <- [String.split(line, ":", parts: 3)],
          ["openspec", "changes", name, ".openspec.yaml"] <- [Path.split(path)],
          name != "archive",
          {:ok, meta} <- [Metadata.parse(text)],
          {n, ""} <- [Integer.parse(Metadata.text(meta, "priority") || "")],
          into: %{},
          do: {name, n}

    render(stored, overrides)
  end

  defp render(stored, overrides) do
    overrides
    |> Enum.reduce(stored, fn
      {name, :none}, acc -> Map.delete(acc, name)
      {name, n}, acc -> Map.put(acc, name, n)
    end)
    |> Enum.sort_by(fn {name, n} -> {n, name} end)
    |> case do
      [] -> "none"
      pairs -> Enum.map_join(pairs, ", ", fn {name, n} -> "#{name} #{n}" end)
    end
  end

  @doc """
  The refusal of a stale command on `subject`, whose current state is
  `rev`, `value`, `person` and `at`.
  """
  @spec stale_text(String.t(), non_neg_integer(), term(), String.t() | nil, DateTime.t()) ::
          String.t()
  def stale_text(subject, rev, value, person, at) do
    set =
      case person do
        nil -> "never set"
        person -> "set by #{person} at #{DateTime.to_iso8601(DateTime.truncate(at, :second))}"
      end

    "stale: #{subject} is at rev #{rev}, #{value || "unset"}, #{set}; read it again and send it with --rev #{rev}"
  end

  @doc "Appends the `steer_stale` event of `person`'s command on `subject` that read `read` while it was at `rev`."
  @spec record_stale(Path.t(), String.t(), map(), term(), non_neg_integer()) :: :ok
  def record_stale(root, subject, by, read, rev) do
    Ash.create!(
      Event,
      %{
        repo_root: root,
        kind: "steer_stale",
        data: %{
          "subject" => subject,
          "person" => by.person,
          "surface" => by.surface,
          "session" => by.session,
          "read" => read,
          "rev" => rev
        }
      },
      action: :record
    )

    :ok
  end

  defp steer(root, subject, value, opts, effect) do
    by = Orchestrator.by(opts)

    with :ok <- required(subject, opts) do
      row = current!(root, subject)
      read = if is_integer(opts[:rev]), do: opts[:rev], else: row.rev

      if read == row.rev do
        apply_at(row, read, value, by, opts, effect)
      else
        {:stale, read}
      end
      |> settled(root, subject, value, by)
    end
  end

  # Read, effect, record (`coding-loop/FR-799`): the effect runs with no
  # connection checked out, then one update filtered on the `rev` read
  # records it. `effect.prepare` runs first; `effect.finish` runs only for
  # the recorded steer, with what `prepare` returned.
  defp apply_at(row, read, value, by, opts, effect) do
    case effect.prepare.() do
      {:ok, :unchanged} ->
        {:unchanged, row}

      {:ok, prepared} ->
        with {:ok, steered} <- record(row, read, value, by.person, opts),
             {:ok, _} <- effect.finish.(prepared),
             do: {:applied, steered}

      {:error, _} = error ->
        error
    end
  end

  defp record(row, read, value, person, opts) do
    update = opts[:record] || (&Ash.update/1)

    row
    |> Ash.Changeset.for_update(:steer, %{value: value, person: person})
    |> Ash.Changeset.filter(expr(rev == ^read))
    |> update.()
    |> case do
      {:ok, steered} ->
        {:ok, steered}

      {:error, error} ->
        if stale?(error),
          do: {:stale, read},
          else: {:error, refused_record(row.subject, error)}
    end
  rescue
    error -> {:error, refused_record(row.subject, error)}
  end

  defp refused_record(subject, error),
    do: "the database refused the record of #{subject}: " <> Exception.message(error)

  defp settled({:applied, row}, _root, _subject, _value, _by), do: {:ok, :applied, row}
  defp settled({:unchanged, row}, _root, _subject, _value, _by), do: {:ok, :already_applied, row}

  defp settled({:stale, read}, root, subject, value, by) do
    fresh = current!(root, subject)

    if read == fresh.rev - 1 and fresh.value == value and fresh.person == by.person do
      {:ok, :already_applied, fresh}
    else
      record_stale(root, subject, by, read, fresh.rev)
      {:error, stale_text(subject, fresh.rev, fresh.value, fresh.person, fresh.updated_at)}
    end
  end

  defp settled({:error, reason}, _root, _subject, _value, _by) when is_binary(reason),
    do: {:error, reason}

  defp settled({:error, error}, _root, _subject, _value, _by),
    do: {:error, Exception.message(error)}

  @doc false
  @spec stale?(term()) :: boolean()
  def stale?(%Ash.Error.Changes.StaleRecord{}), do: true
  def stale?(%{errors: errors}) when is_list(errors), do: Enum.any?(errors, &stale?/1)
  def stale?(_), do: false

  defp current!(root, subject) do
    case Ash.get(Subject, %{repo_root: root, subject: subject}, not_found_error?: false) do
      {:ok, %Subject{} = row} ->
        row

      {:ok, nil} ->
        case Ash.create(Subject, %{repo_root: root, subject: subject}, action: :open) do
          {:ok, row} -> row
          {:error, _taken} -> Ash.get!(Subject, %{repo_root: root, subject: subject})
        end
    end
  end

  defp orchestrator?(opts), do: opts[:by] in [:orchestrator, "orchestrator"]
end
