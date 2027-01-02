defmodule Lagrange.Platform.MigrationClassifier do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  Categorises the top-level operations of what one migration applies going
  forward: its `up/0`, or its `change/0` when it has no `up/0`
  (`deployment/FR-072`).

  Additive DDL, concurrent index creation, and row level security
  (`deployment/FR-383`) and partitions (`deployment/FR-9341`) of a table the same
  migration creates apply. A drop, a rename or a
  narrowing type change is withheld and recorded against the environment. So is
  anything this module cannot read — **including any `execute` whose argument is
  not a literal string**.

  The categories are what a deploy ledger records as withheld, plus
  `:additive` for operations never withheld. `:unclassifiable`
  is not folded into `:drop`: a read `DROP` is a debt, while an unread `execute`
  might be a debt, an index, or nothing.

  ## Fail upward

  Withholding too much yields a runtime error the post-deploy 200-check usually
  catches; withholding too little drops a customer's production data with no
  rollback. So every branch that is not a positively recognised additive form
  answers `:unclassifiable`, and no `true ->` clause lets anything through.

  ⚠️ `modify` is `:narrow_type` unconditionally, even when it widens: the
  `alter` block does not carry the column's real old type. The one exception is
  a table the same migration created earlier by a plain `create table`
  (`deployment/FR-2310`), which no serving release reads; there `modify` and
  `create constraint` are additive, and `remove` stays a drop.

  Deciding it would mean reading the target store's schema, making
  classification depend on the environment being reachable. A safe `ALTER TYPE`
  is occasionally deferred; the reverse mistake rewrites a live column in place.

  ## It reads what Ecto runs forward, and nothing else

  Ecto runs `up/0` when defined and `change/0` otherwise, and this module picks
  the same body. `change/0` is what `mix ecto.gen.migration` generates, so
  reading only `up/0` would fail every generated backend's first publish.
  `down/0` is left as written, so it may reverse an operation that never ran;
  a caller that cuts operations out records that caveat.
  """
  @moduledoc tier: :public

  @typedoc """
  What one operation is.

  Every value but `:additive` names a withheld operation, so a deploy ledger
  that records withheld operations accepts every value but `:additive`.
  """
  @type category :: :additive | :drop | :rename | :narrow_type | :unclassifiable

  defmodule Operation do
    @moduledoc """
    One top-level operation of a migration's `up/0`, categorised.

    `statement` is the **source of the statement**, which is what a deploy
    ledger holds: a ledger that records that something
    was deferred but not what was deferred makes draining it a guess, and the
    thing being guessed at is a `DROP`.
    """
    @moduledoc tier: :extension

    @enforce_keys [:category, :statement]
    defstruct [:category, :statement]

    @type t :: %__MODULE__{
            category: Lagrange.Platform.MigrationClassifier.category(),
            statement: String.t()
          }
  end

  defmodule Entry do
    @moduledoc """
    An `Operation` with the AST nodes it came from still attached.

    For callers that rewrite a migration: a redactor needs the node to find the
    source range to cut, and needs `container` to tell an `alter` block that
    emptied out from one that still has an `add` left in it. Callers who only
    want the categories read `Operation` structs from `classify/1`.
    """

    @enforce_keys [:category, :statement, :node]
    defstruct [:category, :statement, :node, :container]

    @type t :: %__MODULE__{
            category: Lagrange.Platform.MigrationClassifier.category(),
            statement: String.t(),
            node: Macro.t(),
            container: Macro.t() | nil
          }
  end

  # Recognised positively, one list per position. An `alter` block and a
  # migration body accept different things, and one shared list would let a
  # `remove` at the top level be read as the column-dropping one.
  @additive_creates [:table, :index, :unique_index]

  @doc """
  Every operation `source` applies going forward, in the order they appear.

  Answers `{:error, {:unreadable, reason}}` when the file does not parse or has
  neither an `up/0` nor a `change/0` to read. That is not an `:unclassifiable` operation — there is no
  statement to name and nothing to cut — and the caller's answer to it is to
  withhold the whole migration rather than to redact part of one.
  """
  @spec classify(String.t()) ::
          {:ok, [Operation.t()]} | {:error, {:unreadable, String.t()}}
  def classify(source) when is_binary(source) do
    with {:ok, entries} <- analyze(source) do
      {:ok, Enum.map(entries, &%Operation{category: &1.category, statement: &1.statement})}
    end
  end

  @doc """
  As `classify/1`, but keeping the AST node behind each operation.

  Exported for a caller that cuts the exact source range an operation
  occupies. Two walks over the same tree would be two
  places to disagree about what an `alter` block contains.
  """
  @spec analyze(String.t()) :: {:ok, [Entry.t()]} | {:error, {:unreadable, String.t()}}
  def analyze(source) when is_binary(source) do
    with {:ok, quoted} <- parse(source),
         {:ok, body} <- forward_body(quoted) do
      {:ok, body |> statements() |> Enum.flat_map(&entries/1) |> admit_additions()}
    end
  end

  @doc """
  The version a migration file's name declares, or `:error`.

  Ecto's own convention and nothing more: the digits before the first
  underscore. Read from the name rather than from the module, because the name
  is what `schema_migrations` records and what a rollback unwinds by.
  """
  @spec version_from_path(String.t()) :: {:ok, integer()} | :error
  def version_from_path(path) when is_binary(path) do
    with [digits | _] <- path |> Path.basename() |> String.split("_", parts: 2),
         {version, ""} <- Integer.parse(digits) do
      {:ok, version}
    else
      _other -> :error
    end
  end

  defp parse(source) do
    case Sourceror.parse_string(source) do
      {:ok, quoted} ->
        {:ok, quoted}

      {:error, reason} ->
        {:error, {:unreadable, "the migration does not parse: #{inspect(reason)}"}}
    end
  end

  # `def up do ... end`, or `def change do ... end` when there is no `up/0`,
  # wherever in the module it sits.
  defp forward_body(quoted) do
    case {bodies(quoted, :up), bodies(quoted, :change)} do
      {[body], _change} ->
        {:ok, body}

      {[], [body]} ->
        {:ok, body}

      {[], []} ->
        {:error,
         {:unreadable,
          "the migration declares neither up/0 nor change/0, so what it would apply cannot be read"}}

      {[], several} ->
        {:error, {:unreadable, "the migration declares #{length(several)} change/0 clauses"}}

      {several, _change} ->
        {:error, {:unreadable, "the migration declares #{length(several)} up/0 clauses"}}
    end
  end

  defp bodies(quoted, name) do
    quoted
    |> Macro.prewalk([], fn
      {:def, _, [{^name, _, args}, [{{:__block__, _, [:do]}, body}]]} = node, acc
      when args in [nil, []] ->
        {node, [body | acc]}

      node, acc ->
        {node, acc}
    end)
    |> elem(1)
  end

  defp statements({:__block__, _meta, statements}), do: statements
  defp statements(single), do: [single]

  defp entries({:alter, _, [_table, [{{:__block__, _, [:do]}, block}]]} = node) do
    block
    |> statements()
    |> Enum.map(fn inner ->
      %Entry{
        category: alter_category(inner),
        statement: to_source(inner),
        node: inner,
        container: node
      }
    end)
  end

  defp entries(node),
    do: [%Entry{category: category(node), statement: to_source(node), node: node}]

  defp category({create, _, [subject | _rest]}) when create in [:create, :create_if_not_exists] do
    if additive_create?(subject), do: :additive, else: :unclassifiable
  end

  defp category({drop, _, _args}) when drop in [:drop, :drop_if_exists], do: :drop
  defp category({:rename, _, _args}), do: :rename

  # `flush()` orders the statements around it and changes no schema.
  defp category({:flush, _, args}) when args in [nil, []], do: :additive

  defp category({:execute, _, [statement | _down]}), do: execute_category(statement)

  defp category(_other), do: :unclassifiable

  defp alter_category({add, _, _args}) when add in [:add, :add_if_not_exists], do: :additive
  defp alter_category({remove, _, _args}) when remove in [:remove, :remove_if_exists], do: :drop
  defp alter_category({:modify, _, _args}), do: :narrow_type
  defp alter_category(_other), do: :unclassifiable

  defp additive_create?({name, _, _args}) when name in @additive_creates, do: true

  # `create index(...)` wrapped in `if_not_exists(...)` and nothing else. Every
  # other subject -- a constraint, a view, something a plugin defines -- is a
  # shape this module has not read, and reads as unclassifiable rather than as
  # "probably fine".
  defp additive_create?({:if_not_exists, _, [subject | _]}), do: additive_create?(subject)
  defp additive_create?(_other), do: false

  # ⚠️ An `execute` whose argument is not a literal string cannot be read, so it
  # is withheld. Letting it fall through to `:additive` sends unattended,
  # agent-authored SQL to a customer's production store uninspected.
  defp execute_category(statement) do
    case literal(statement) do
      {:ok, sql} when is_binary(sql) -> sql_category(sql)
      _other -> :unclassifiable
    end
  end

  defp admit_additions(entries) do
    {admitted, _known} =
      Enum.map_reduce(entries, {MapSet.new(), %{}}, fn entry, {created, added} ->
        case partitions_on(entry, created) do
          {:ok, created} ->
            {%{entry | category: :additive}, {created, %{}}}

          :error ->
            admitted? = admitted_on?(entry, created) or check_on_added_column?(entry, added)
            operation = if admitted?, do: %{entry | category: :additive}, else: entry

            {operation, {remember_created(entry, created), remember_column(entry, added)}}
        end
      end)

    admitted
  end

  defp admitted_on?(entry, created),
    do: rls_on?(entry, created) or modify_on?(entry, created) or constraint_on?(entry, created)

  defp remember_column(
         %Entry{
           node: {:add, _, [column, type, opts]},
           container: {:alter, _, [{:table, _, [table]} | _]}
         },
         added
       ) do
    with {:ok, table} <- identifier(table),
         {:ok, column} <- identifier(column),
         {:ok, :text} <- literal(type),
         {:ok, %{default: default} = options} <- literal_options(opts, [:default, :null]),
         true <- is_binary(default) and is_boolean(Map.get(options, :null, true)) do
      Map.put(added, {table, column}, default)
    else
      _other -> added
    end
  end

  defp remember_column(%Entry{node: {:execute, _, _}}, _added), do: %{}

  defp remember_column(%Entry{category: category}, _added)
       when category in [:drop, :rename, :narrow_type],
       do: %{}

  defp remember_column(_entry, added), do: added

  defp check_on_added_column?(
         %Entry{
           category: :unclassifiable,
           container: nil,
           node: {:create, _, [{:constraint, _, [table, name, opts]}]}
         },
         added
       ) do
    with {:ok, table} <- identifier(table),
         {:ok, _name} <- identifier(name),
         {:ok, %{check: check, validate: false}} <- literal_options(opts, [:check, :validate]),
         {:ok, column, values} <- enum_check(check),
         {:ok, default} <- Map.fetch(added, {table, column}) do
      default in values
    else
      _other -> false
    end
  end

  defp check_on_added_column?(_entry, _added), do: false

  defp identifier(ast) do
    with {:ok, value} when is_atom(value) or is_binary(value) <- literal(ast),
         false <- value in [nil, true, false],
         name = to_string(value),
         true <- Regex.match?(~r/\A[a-z_][a-z0-9_]{0,62}\z/, name) do
      {:ok, name}
    else
      _other -> :error
    end
  end

  defp literal_options(opts, keys) when is_list(opts) do
    Enum.reduce_while(opts, {:ok, %{}}, fn
      {key, value}, {:ok, options} ->
        with {:ok, key} <- literal(key),
             true <- key in keys and not Map.has_key?(options, key),
             {:ok, value} <- option_value(key, value) do
          {:cont, {:ok, Map.put(options, key, value)}}
        else
          _other -> {:halt, :error}
        end

      _other, _acc ->
        {:halt, :error}
    end)
  end

  defp literal_options(_opts, _keys), do: :error

  defp option_value(:check, {:sigil_s, _, [{:<<>>, _, [sql]}, []]}) when is_binary(sql) do
    if String.contains?(sql, "\\"), do: :error, else: {:ok, sql}
  end

  defp option_value(:check, ast), do: rls_sql(ast)
  defp option_value(_key, ast), do: literal(ast)

  @sql_text ~S{'(?:[^'\\\x00]|'')*'}

  defp enum_check(check) when is_binary(check) do
    case Regex.run(
           ~r/\A\s*"([a-z_][a-z0-9_]{0,62})"\s+(?i:IN)\s*\(\s*(#{@sql_text}(?:\s*,\s*#{@sql_text})*)\s*\)\s*\z/,
           check
         ) do
      [_, column, values] ->
        values =
          Regex.scan(~r/#{@sql_text}/, values)
          |> Enum.map(fn [literal] ->
            literal |> binary_part(1, byte_size(literal) - 2) |> String.replace("''", "'")
          end)

        {:ok, column, values}

      nil ->
        :error
    end
  end

  defp enum_check(_check), do: :error

  defp remember_created(
         %Entry{node: {:create, _, [{:table, _, [table | _] = args} | _]}},
         created
       ) do
    case literal(table) do
      {:ok, name} when (is_atom(name) or is_binary(name)) and name not in [nil, true, false] ->
        if no_prefix?(args), do: MapSet.put(created, to_string(name)), else: created

      _other ->
        created
    end
  end

  defp remember_created(_entry, created), do: created

  defp modify_on?(
         %Entry{
           category: :narrow_type,
           node: {:modify, _, _},
           container: {:alter, _, [{:table, _, [table | _] = args} | _]}
         },
         created
       ),
       do: created_table?(table, args, created)

  defp modify_on?(_entry, _created), do: false

  defp constraint_on?(
         %Entry{
           category: :unclassifiable,
           container: nil,
           node: {:create, _, [{:constraint, _, [table | _] = args} | _]}
         },
         created
       ),
       do: created_table?(table, args, created)

  defp constraint_on?(_entry, _created), do: false

  defp created_table?(table, args, created) do
    case literal(table) do
      {:ok, name} when is_atom(name) or is_binary(name) ->
        no_prefix?(args) and MapSet.member?(created, to_string(name))

      _other ->
        false
    end
  end

  # A `prefix:` names another schema, so it is not the table that was created.
  defp no_prefix?(args) do
    not Enum.any?(args, fn
      {:__block__, _, [list]} when is_list(list) -> prefix_key?(list)
      list when is_list(list) -> prefix_key?(list)
      _other -> false
    end)
  end

  defp prefix_key?(list) do
    Enum.any?(list, fn
      {{:__block__, _, [:prefix]}, _value} -> true
      {:prefix, _value} -> true
      _other -> false
    end)
  end

  defp rls_on?(
         %Entry{category: :unclassifiable, container: nil, node: {:execute, _, [statement | _]}},
         created
       ) do
    with {:ok, sql} when is_binary(sql) <- rls_sql(statement),
         {:ok, table} <- rls_table(sql) do
      MapSet.member?(created, table)
    else
      _other -> false
    end
  end

  defp rls_on?(_entry, _created), do: false

  # A string or a `~S` sigil, which has no interpolation to read.
  defp rls_sql({:sigil_S, _, [{:<<>>, _, [sql]}, _mods]}) when is_binary(sql), do: {:ok, sql}
  defp rls_sql(statement), do: literal(statement)

  @rls_table ~S{(?:"?public"?\.)?"?([a-z_][a-z0-9_]*)"?}

  defp rls_alter,
    do:
      Regex.compile!(
        "\\AALTER\\s+TABLE\\s+#{@rls_table}\\s+(?:ENABLE|FORCE)\\s+ROW\\s+LEVEL\\s+SECURITY\\s*;?\\z",
        "i"
      )

  defp rls_policy,
    do: Regex.compile!("\\ACREATE\\s+POLICY\\s+\\S+\\s+ON\\s+#{@rls_table}(?:\\s|\\z)", "i")

  # One statement only: a second one after a `;` is read by nothing here.
  defp rls_table(sql) do
    sql = String.trim(sql)

    if String.contains?(String.trim_trailing(sql, ";"), ";"),
      do: :error,
      else: security_table(sql)
  end

  defp security_table(sql) do
    cond do
      match = Regex.run(rls_alter(), sql) ->
        {:ok, Enum.at(match, 1) |> String.downcase()}

      Regex.match?(rls_policy(), sql) ->
        [_all, table] = Regex.run(rls_policy(), sql)
        {:ok, String.downcase(table)}

      true ->
        :error
    end
  end

  # `deployment/FR-9341`: an `execute` string, bare or wrapped in one
  # `DO $$ BEGIN ... END $$`, every statement of which is a partition of a
  # created table, row level security on a created table, or `DROP POLICY IF
  # EXISTS` on a partition an earlier statement of the same string made, and at
  # least one of which is a partition. Answers the created tables after it.
  defp partitions_on(
         %Entry{category: :unclassifiable, container: nil, node: {:execute, _, [statement | _]}},
         created
       ) do
    with {:ok, sql} when is_binary(sql) <- rls_sql(statement),
         {:ok, pieces} <- partition_statements(sql),
         {:ok, {created, _made, true}} <-
           reduce_ok(pieces, {created, MapSet.new(), false}, &partition_step/2) do
      {:ok, created}
    else
      _other -> :error
    end
  end

  defp partitions_on(_entry, _created), do: :error

  defp partition_statements(sql) do
    body =
      case Regex.run(do_block(), sql) do
        [_all, inner] -> inner
        nil -> sql
      end

    if String.contains?(body, "$"),
      do: :error,
      else:
        {:ok, body |> String.split(";") |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))}
  end

  defp reduce_ok(list, acc, fun) do
    Enum.reduce_while(list, {:ok, acc}, fn item, {:ok, acc} ->
      case fun.(item, acc) do
        {:ok, acc} -> {:cont, {:ok, acc}}
        :error -> {:halt, :error}
      end
    end)
  end

  defp partition_step(sql, {created, made, _partitioned?} = state) do
    case partition_form(sql) do
      {:partition_of, child, parent} ->
        if MapSet.member?(created, parent),
          do: {:ok, {MapSet.put(created, child), MapSet.put(made, child), true}},
          else: :error

      {:attach, parent, child} ->
        if MapSet.member?(created, parent) and MapSet.member?(created, child),
          do: {:ok, {created, made, true}},
          else: :error

      {:drop_policy, table} ->
        if MapSet.member?(made, table), do: {:ok, state}, else: :error

      {:security, table} ->
        if MapSet.member?(created, table), do: {:ok, state}, else: :error

      :error ->
        :error
    end
  end

  defp partition_form(sql) do
    cond do
      match = Regex.run(partition_of(), sql) ->
        [_all, child, parent] = Enum.map(match, &String.downcase/1)
        {:partition_of, child, parent}

      match = Regex.run(attach_partition(), sql) ->
        [_all, parent, child] = Enum.map(match, &String.downcase/1)
        {:attach, parent, child}

      match = Regex.run(drop_policy_if_exists(), sql) ->
        {:drop_policy, match |> Enum.at(1) |> String.downcase()}

      true ->
        with {:ok, table} <- security_table(sql), do: {:security, table}
    end
  end

  defp do_block,
    do: ~r/\A\s*DO\s+\$\$\s*BEGIN\s(.*)\sEND\s*;?\s*\$\$\s*;?\s*\z/is

  @partition_bound ~S{(?:DEFAULT|FOR\s+VALUES\s+(?:FROM|IN|WITH)\s*\(.*\))}

  defp partition_of,
    do:
      Regex.compile!(
        "\\ACREATE\\s+TABLE\\s+(?:IF\\s+NOT\\s+EXISTS\\s+)?#{@rls_table}\\s+PARTITION\\s+OF\\s+#{@rls_table}\\s+#{@partition_bound}\\z",
        "is"
      )

  defp attach_partition,
    do:
      Regex.compile!(
        "\\AALTER\\s+TABLE\\s+(?:ONLY\\s+)?#{@rls_table}\\s+ATTACH\\s+PARTITION\\s+#{@rls_table}\\s+#{@partition_bound}\\z",
        "is"
      )

  defp drop_policy_if_exists,
    do: Regex.compile!("\\ADROP\\s+POLICY\\s+IF\\s+EXISTS\\s+\\S+\\s+ON\\s+#{@rls_table}\\z", "i")

  # Positively recognised, and nothing else. Concurrent index creation is the
  # one raw statement a publish applies, so it is the one raw
  # statement recognised here.
  defp sql_category(sql) do
    normalised = sql |> String.trim() |> String.upcase()

    cond do
      Regex.match?(
        ~r/\AALTER\s+TABLE\s+[\w".]+\s+ALTER\s+COLUMN\s+[\w"]+\s+DROP\s+NOT\s+NULL\s*;?\z/,
        normalised
      ) ->
        :additive

      String.contains?(normalised, "DROP") ->
        :unclassifiable

      Regex.match?(~r/\ACREATE\s+(UNIQUE\s+)?INDEX\s/, normalised) ->
        :additive

      Regex.match?(~r/\ACREATE\s+EXTENSION\s+IF\s+NOT\s+EXISTS\s+[\w"]+\s*;?\z/, normalised) ->
        :additive

      true ->
        :unclassifiable
    end
  end

  # Sourceror wraps literals in a `:__block__` so it can carry their formatting.
  defp literal({:__block__, _meta, [value]}), do: {:ok, value}
  defp literal(value) when is_binary(value), do: {:ok, value}
  defp literal(_other), do: :error

  # ⚠️ The locals are named here because Sourceror would ask `Mix.Tasks.Format`,
  # and a release carries no Mix: every production publish would die in `migrating`.
  # The list is ecto_sql's exported `locals_without_parens`.
  @migration_locals [
    add: 2,
    add: 3,
    add_if_not_exists: 2,
    add_if_not_exists: 3,
    alter: 2,
    create: 1,
    create: 2,
    create_if_not_exists: 1,
    create_if_not_exists: 2,
    drop: 1,
    drop: 2,
    drop_if_exists: 1,
    drop_if_exists: 2,
    execute: 1,
    execute: 2,
    modify: 2,
    modify: 3,
    remove: 1,
    remove: 2,
    remove: 3,
    remove_if_exists: 1,
    remove_if_exists: 2,
    rename: 2,
    rename: 3,
    timestamps: 1
  ]

  defp to_source(node),
    do: node |> Sourceror.to_string(locals_without_parens: @migration_locals) |> String.trim()
end
