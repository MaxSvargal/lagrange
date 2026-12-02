if Mix.env() == :test do
  defmodule Lagrange.Examples.Lock do
    @moduledoc """
    The derived-key lock (`verification/FR-1236`): a domain suite with
    `lock: true` (or a path) compares the subject keys it derives with the
    committed lock file, `derived.lock` by default, one key per row. A key
    in the lock that the suite no longer derives fails the run, naming the
    key and the declaration it came from; a row ending in `# change: <id>`
    records the change that retired its key and fails nothing. A run with
    `LAGRANGE_EXAMPLES_WRITE=1` adds the keys the lock lacks, and with
    `LAGRANGE_EXAMPLES_CHANGE=<id>` ends each gone key's row in that tail.
    Rows are never deleted: the file is a bookkeeping register.
    """
    @moduledoc tier: :internal

    @file_name "derived.lock"
    @header "# Derived subject keys of the domain suites (verification/FR-1236); rows only join."
    @tail ~r/^(.*?)\s+#\s*change:\s*(\S+)\s*$/

    @type row :: %{key: String.t(), change: String.t() | nil}

    @doc "The `lock:` option of a domain suite as a path, or nil: `true` is `derived.lock`."
    @spec path(boolean() | Path.t() | nil) :: Path.t() | nil
    def path(true), do: @file_name
    def path(path) when is_binary(path), do: path
    def path(_off), do: nil

    @doc """
    The suite's lock test: writes the lock when the run writes, else checks
    it, and raises naming every gone key. `owned` are the subject prefixes
    (`Resource.action/`) whose rows this suite answers for.
    """
    @spec assert!(Path.t(), [String.t()], [String.t()]) :: :ok
    def assert!(path, owned, derived) do
      result =
        if Lagrange.Env.get("LAGRANGE_EXAMPLES_WRITE") in ["1", "true"],
          do: write(path, owned, derived, Lagrange.Env.get("LAGRANGE_EXAMPLES_CHANGE")),
          else: check(path, owned, derived)

      case result do
        :ok -> :ok
        {:error, gone} -> raise ExUnit.AssertionError, message: Enum.join(gone, "\n")
      end
    end

    @doc "Compares `derived` with the lock at `path` for the rows `owned` names."
    @spec check(Path.t(), [String.t()], [String.t()]) :: :ok | {:error, [String.t()]}
    def check(path, owned, derived) do
      derived = MapSet.new(derived)

      gone =
        for row <- read(path),
            owned?(row.key, owned),
            is_nil(row.change),
            not MapSet.member?(derived, row.key),
            do: gone(row.key, path)

      if gone == [], do: :ok, else: {:error, gone}
    end

    @doc """
    Adds the keys of `derived` the lock lacks. A gone key's row gets the
    `# change: <id>` tail when `change` is given; otherwise it stays and is
    returned as a failure.
    """
    @spec write(Path.t(), [String.t()], [String.t()], String.t() | nil) ::
            :ok | {:error, [String.t()]}
    def write(path, owned, derived, change \\ nil) do
      :global.trans({{__MODULE__, Path.expand(path)}, self()}, fn ->
        rows = read(path)
        held = MapSet.new(rows, & &1.key)
        derived = MapSet.new(derived)

        {rows, failures} =
          Enum.map_reduce(rows, [], fn row, failures ->
            cond do
              not owned?(row.key, owned) or row.change != nil or
                  MapSet.member?(derived, row.key) ->
                {row, failures}

              change ->
                {%{row | change: change}, failures}

              true ->
                {row, [gone(row.key, path) | failures]}
            end
          end)

        added = for key <- Enum.sort(derived), key not in held, do: %{key: key, change: nil}

        File.mkdir_p!(Path.dirname(path))
        File.write!(path, @header <> "\n" <> Enum.map_join(rows ++ added, "", &render/1))
        if failures == [], do: :ok, else: {:error, Enum.reverse(failures)}
      end)
    end

    @doc "The rows of the lock at `path`, or none."
    @spec read(Path.t()) :: [row()]
    def read(path) do
      case File.read(path) do
        {:ok, text} ->
          for line <- String.split(text, "\n"),
              not String.starts_with?(line, "#"),
              String.trim(line) != "" do
            case Regex.run(@tail, line) do
              [_, key, change] -> %{key: String.trim(key), change: change}
              nil -> %{key: String.trim(line), change: nil}
            end
          end

        {:error, :enoent} ->
          []
      end
    end

    defp gone(key, path) do
      "#{key}: in #{path}, yet no longer derived (#{origin(key)}); restore the declaration, " <>
        "or end the row in `# change: <id>` (LAGRANGE_EXAMPLES_WRITE=1 LAGRANGE_EXAMPLES_CHANGE=<id>)"
    end

    defp origin(key) do
      case String.split(key, "/", parts: 2) do
        [subject, example] ->
          case String.split(example, "/") do
            [kind, field] when kind in ["another_tenant_reference", "without_argument"] ->
              "#{subject}, field `#{field}`, #{kind}"

            [field, kind] ->
              "#{subject}, field `#{field}`, #{kind}"

            _other ->
              "#{subject}, example `#{example}`"
          end

        _subject ->
          key
      end
    end

    defp owned?(key, owned), do: Enum.any?(owned, &String.starts_with?(key, &1))

    defp render(%{key: key, change: nil}), do: key <> "\n"
    defp render(%{key: key, change: change}), do: "#{key}  # change: #{change}\n"
  end
end
