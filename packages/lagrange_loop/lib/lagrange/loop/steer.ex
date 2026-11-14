defmodule Lagrange.Loop.Steer do
  @moduledoc """
  Steering with a version (`coding-loop/FR-207`). Each steerable subject
  of a repository, the `priority` order (the open changes that carry a
  priority, in that order) and the `limits`, has a `rev` in
  `Lagrange.Loop.Store.Subject`; a ledger entry carries its own.

  A command carries the `rev` it read and applies only while the subject
  is still there: the update is filtered on that `rev` in the database, so
  of two clients that read the same `rev` exactly one applies. The other
  is refused as `stale` with the subject's current `rev`, value, person
  and time, and one `steer_stale` event. A repeat by the same person of
  the command that set the current value, one `rev` behind, answers
  `already applied`. A command from the MCP server (`surface: "mcp"`) or
  with `by: :orchestrator` must carry a `rev`; a person at a terminal may
  omit it and acts on the current one.
  """
  @moduledoc tier: :internal

  require Ash.Query
  import Ash.Expr, only: [expr: 1]

  alias Gatehouse.OpenSpec.Metadata
  alias Lagrange.Loop.{Limits, Orchestrator, Priority}
  alias Lagrange.Loop.Store.{Event, Subject}

  @subjects ["limits", "priority"]

  @type outcome :: {:ok, :applied | :already_applied, struct()} | {:error, String.t()}

  @doc "The steerable subjects of a repository, as `brief` and `status` print their `rev`."
  @spec subjects() :: [String.t()]
  def subjects, do: @subjects

  @doc "The `rev` of each subject of `root`, 0 for one never steered."
  @spec revs(Path.t()) :: [{String.t(), non_neg_integer()}]
  def revs(root) do
    stored =
      Subject
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.read!()
      |> Map.new(&{&1.subject, &1.rev})

    Enum.map(@subjects, &{&1, Map.get(stored, &1, 0)})
  end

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
  as `Lagrange.Loop.Orchestrator.by/1` takes them.
  """
  @spec priority(Path.t(), String.t(), non_neg_integer() | :none, keyword()) :: outcome()
  def priority(root, change, value, opts \\ []) do
    by = if orchestrator?(opts), do: :orchestrator, else: :person

    steer(root, "priority", order(root, %{change => value}), opts, fn ->
      Priority.set(root, change, value, Keyword.take(opts, [:actor]) ++ [by: by])
    end)
  end

  @doc "Sets the machine's limit of turns at once to `turns` (`nil` unsets it), as a steer of `limits`."
  @spec limits(Path.t(), pos_integer() | nil, keyword()) :: outcome()
  def limits(root, turns, opts \\ []) do
    steer(root, "limits", "turns #{turns || "none"}", opts, fn ->
      {:ok, Limits.set_turns(turns)}
    end)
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

      root
      |> apply_at(row, value, by, opts, effect)
      |> settled(root, subject, value, by)
    end
  end

  # The filter on `rev` is the condition: the database applies the update
  # only while the row still has the `rev` read. A person who sent none
  # locks the row and reads its `rev` first.
  defp apply_at(root, row, value, by, opts, effect) do
    Ash.transact(Subject, fn ->
      read =
        case opts[:rev] do
          rev when is_integer(rev) -> rev
          _ -> locked!(root, row.subject).rev
        end

      row
      |> Ash.Changeset.for_update(:steer, %{value: value, person: by.person})
      |> Ash.Changeset.filter(expr(rev == ^read))
      |> Ash.update()
      |> case do
        {:ok, steered} ->
          with {:ok, _} <- effect.(), do: {:applied, steered}

        {:error, error} ->
          if stale?(error), do: {:stale, read}, else: {:error, error}
      end
    end)
  end

  defp settled({:ok, {:applied, row}}, _root, _subject, _value, _by), do: {:ok, :applied, row}

  defp settled({:ok, {:stale, read}}, root, subject, value, by) do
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

  defp locked!(root, subject) do
    Subject
    |> Ash.Query.filter(repo_root == ^root and subject == ^subject)
    |> Ash.Query.lock(:for_update)
    |> Ash.read_one!()
  end

  defp orchestrator?(opts), do: opts[:by] in [:orchestrator, "orchestrator"]
end
