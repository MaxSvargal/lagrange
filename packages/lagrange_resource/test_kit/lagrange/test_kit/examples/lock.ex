if Mix.env() == :test do
  defmodule Lagrange.Examples.Lock do
    @moduledoc """
    The derived-key lock (`verification/FR-1236`): a domain suite with
    `lock: path` compares the subject keys it derives with the committed
    lock file, one key per row. A key in the lock that the suite no longer
    derives fails the run, naming the key and the example it named; a row
    that ends in `# change: <id>` records the change that retired its key and
    fails nothing. `mix lagrange.examples.write` adds the keys the lock lacks,
    and with `--change <id>` ends each row whose key is gone in that tail.
    Rows are never deleted: the file is a bookkeeping register. A lock path
    with no file fails the run unless the run writes it.
    """
    @moduledoc tier: :internal

    alias Lagrange.Examples.Info

    @header "# Derived subject keys of the domain suites (verification/FR-1236); rows only join."

    @doc """
    Checks the keys `derived` against the lock at `path` for the rows of
    `resources`; writes the lock instead when the run writes.
    """
    @spec check(Path.t(), [module()], [String.t()]) :: :ok | {:error, [String.t()]}
    def check(path, resources, derived) do
      derived = MapSet.new(derived)
      prefixes = Enum.map(resources, &(Info.key(&1) <> "."))

      cond do
        Lagrange.Env.get("LAGRANGE_EXAMPLES_WRITE") in ["1", "true"] ->
          write(path, prefixes, derived, Lagrange.Env.get("LAGRANGE_EXAMPLES_CHANGE"))

        not File.regular?(path) ->
          {:error, [missing(path)]}

        true ->
          compare(read(path), prefixes, derived, path)
      end
    end

    # A lock the suite names and the tree lacks holds nothing, so it fails rather than reading
    # as no rows (`report-what-the-kit-could-not-check`).
    defp missing(path) do
      "#{path}: no lock file, so no derived key is held; write it with " <>
        "MIX_ENV=test mix lagrange.examples.write and commit it"
    end

    @doc "Raises naming every gone key, as a test of the suite."
    @spec assert!(Path.t(), [module()], [String.t()]) :: :ok
    def assert!(path, resources, derived) do
      case check(path, resources, derived) do
        :ok ->
          :ok

        {:error, failures} ->
          raise ExUnit.AssertionError, message: Enum.join(failures, "\n")
      end
    end

    defp compare(rows, prefixes, derived, path) do
      gone =
        for row <- rows,
            owned?(row.key, prefixes),
            is_nil(row.change),
            not MapSet.member?(derived, row.key),
            do: gone(row.key, path)

      if gone == [], do: :ok, else: {:error, gone}
    end

    defp gone(key, path) do
      "#{key}: in #{path}, yet no longer derived (#{origin(key)}); restore the declaration, " <>
        "or end the row in `# change: <id>` (mix lagrange.examples.write --change <id>)"
    end

    defp origin(key) do
      case key |> String.split("/", parts: 2) do
        [subject, example] ->
          case String.split(example, "/") do
            ["another_tenant_reference", field] ->
              "#{subject}, reference `#{field}` from another tenant"

            ["without_argument", argument] ->
              "#{subject}, read without argument `#{argument}`"

            [field, kind] ->
              "#{subject}, field `#{field}`, #{kind}"

            _ ->
              "#{subject}, example `#{example}`"
          end

        _ ->
          key
      end
    end

    defp owned?(key, prefixes), do: Enum.any?(prefixes, &String.starts_with?(key, &1))

    defp write(path, prefixes, derived, change) do
      :global.trans({{__MODULE__, Path.expand(path)}, self()}, fn ->
        rows = read(path)
        held = MapSet.new(rows, & &1.key)

        {rows, failures} =
          Enum.map_reduce(rows, [], fn row, failures ->
            cond do
              not owned?(row.key, prefixes) or row.change != nil or
                  MapSet.member?(derived, row.key) ->
                {row, failures}

              change ->
                {%{row | change: change}, failures}

              true ->
                {row, [gone(row.key, path) | failures]}
            end
          end)

        added =
          for key <- Enum.sort(derived),
              not MapSet.member?(held, key),
              do: %{key: key, change: nil}

        File.mkdir_p!(Path.dirname(path))
        File.write!(path, Enum.map_join([%{header: @header} | rows ++ added], "", &render/1))
        if failures == [], do: :ok, else: {:error, Enum.reverse(failures)}
      end)
    end

    @doc "The rows of the lock at `path`, or none."
    @spec read(Path.t()) :: [%{key: String.t(), change: String.t() | nil}]
    def read(path) do
      case File.read(path) do
        {:ok, text} ->
          for line <- String.split(text, "\n"),
              not String.starts_with?(line, "#"),
              String.trim(line) != "" do
            case Regex.run(~r/^(.*?)\s+#\s*change:\s*(\S+)\s*$/, line) do
              [_, key, change] -> %{key: key, change: change}
              nil -> %{key: String.trim(line), change: nil}
            end
          end

        {:error, :enoent} ->
          []
      end
    end

    defp render(%{header: header}), do: header <> "\n"
    defp render(%{key: key, change: nil}), do: key <> "\n"
    defp render(%{key: key, change: change}), do: "#{key}  # change: #{change}\n"
  end
end
