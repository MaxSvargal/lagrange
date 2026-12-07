defmodule Gatehouse.OpenSpec.PromotedPointers do
  @moduledoc """
  The promotion ledger, `<root>/promoted.tsv`: one `change<TAB>test<TAB>live`
  row per archived contract test (`testing/FR-080`). Its rows whose live test
  is gone, and their repair through git's recorded renames (`testing/FR-023`).
  A live column that points outside the repository names the scenario id its
  test keys instead of a path (`testing/FR-943`); `rekey/3` rewrites such paths.
  """
  @moduledoc tier: :public

  @type row :: %{change: String.t(), test: String.t(), live: String.t(), line: pos_integer()}

  @doc "The promotion ledger under an OpenSpec `dir`."
  def ledger(dir), do: Path.join(dir, "promoted.tsv")

  @doc """
  The ledger's rows under `root`, in file order, with `{:malformed, line}`
  for a line that is not three tab-separated columns. A missing ledger has
  no rows.
  """
  @spec read(Path.t(), String.t()) :: [row() | {:malformed, pos_integer()}]
  def read(root, dir) do
    case File.read(Path.join(root, ledger(dir))) do
      {:ok, body} ->
        for {text, line} <- body |> String.split("\n") |> Enum.with_index(1),
            text != "" and not String.starts_with?(text, "#") do
          case String.split(text, "\t") do
            [change, test, live] -> %{change: change, test: test, live: live, line: line}
            _ -> {:malformed, line}
          end
        end

      {:error, _} ->
        []
    end
  end

  @id ~r/^[a-z][a-z0-9-]*\/FR-\d+\/S\d+$/
  @key_tag ~r/\b(?:subject|scenario):\s*(\[[^\]]*\]|"[^"]*")/
  @key_id ~r/^([a-z][a-z0-9-]*\/FR-\d+\/S\d+)(?:\/|$)/
  @test_globs [
    "test/**/*_test.exs",
    "ops/test/**/*_test.exs",
    "{apps,packages}/*/test/**/*_test.exs"
  ]

  @doc "Whether a live column names a scenario id rather than a path."
  @spec id?(String.t()) :: boolean()
  def id?(live), do: Regex.match?(@id, live)

  @doc """
  The scenario ids the test file at `path` keys by a `subject:` or
  `scenario:` tag, a behaviour suffix dropped, in file order.
  """
  @spec keys_in(Path.t()) :: [String.t()]
  def keys_in(path) do
    case File.read(path) do
      {:ok, body} ->
        for [_, value] <- Regex.scan(@key_tag, body),
            [_, key] <- Regex.scan(~r/"([^"]*)"/, value),
            [_, id] <- [Regex.run(@key_id, key)],
            uniq: true,
            do: id

      {:error, _} ->
        []
    end
  end

  @doc "Every scenario id a test file under `root` keys."
  @spec keyed(Path.t()) :: MapSet.t(String.t())
  def keyed(root) do
    for rel <- Gatehouse.SourceRules.listed(root, @test_globs, excluded: true),
        key <- keys_in(Path.join(root, rel)),
        into: MapSet.new(),
        do: key
  end

  @doc "Each ledger row under `root` whose live test does not exist; an id row is never stale."
  @spec stale(Path.t(), String.t() | nil) :: [row()]
  def stale(root, dir \\ nil) do
    dir = dir || Gatehouse.OpenSpec.settings(root)[:root]

    for %{} = row <- read(root, dir),
        not id?(row.live),
        not File.exists?(Path.join(root, row.live)),
        do: row
  end

  @doc """
  The row's live path when it is missing under `root` and exists under one
  of `upstreams`, as `{upstream, ids}` with the scenario ids that file keys;
  `nil` otherwise.
  """
  @spec outside(Path.t(), [Path.t()], row()) :: {Path.t(), [String.t()]} | nil
  def outside(root, upstreams, row) do
    with false <- id?(row.live),
         false <- File.exists?(Path.join(root, row.live)),
         upstream when is_binary(upstream) <-
           Enum.find(upstreams, &File.exists?(Path.join(&1, row.live))) do
      {upstream, keys_in(Path.join(upstream, row.live))}
    else
      _ -> nil
    end
  end

  @doc """
  Rewrites each row whose live path points into an upstream root and whose
  test keys a scenario id to that id: the archived change's contract
  scenario for the row's test when the file keys it, else the file's first
  key. Returns `{rekeyed, left}`, `left` naming the rows whose file keys no id.
  """
  @spec rekey(Path.t(), String.t() | nil, [Path.t()] | nil) ::
          {[%{change: String.t(), test: String.t(), from: String.t(), to: String.t()}], [row()]}
  def rekey(root, dir \\ nil, upstreams \\ nil) do
    settings = Gatehouse.OpenSpec.settings(root)
    dir = dir || settings[:root]
    upstreams = upstreams || Enum.map(settings[:upstream], &Path.expand(&1, root))

    {rekeyed, left} =
      for %{} = row <- read(root, dir),
          {_upstream, keys} <- [outside(root, upstreams, row)],
          reduce: {[], []} do
        {rekeyed, left} ->
          case keys do
            [] ->
              {rekeyed, [row | left]}

            [first | _] ->
              to = Enum.find(contract_ids(root, dir, row), first, &(&1 in keys))

              {[
                 %{change: row.change, test: row.test, from: row.live, to: to, line: row.line}
                 | rekeyed
               ], left}
          end
      end

    if rekeyed != [], do: rewrite(Path.join(root, ledger(dir)), rekeyed)
    {rekeyed |> Enum.reverse() |> Enum.map(&Map.delete(&1, :line)), Enum.reverse(left)}
  end

  defp contract_ids(root, dir, row) do
    path =
      Path.join([
        root,
        Gatehouse.OpenSpec.Tree.changes_dir(dir),
        "archive",
        row.change,
        "contract.yaml"
      ])

    case File.exists?(path) && YamlElixir.read_from_file(path) do
      {:ok, %{"scenarios" => scenarios}} when is_list(scenarios) ->
        for %{"id" => id, "test" => test} <- scenarios, test == row.test, do: id

      _ ->
        []
    end
  end

  @doc """
  Rewrites each stale row's live path to its latest name in git's renames,
  and returns the rows it rewrote. A path with no recorded rename, or whose
  last name is gone too, is left as it is.
  """
  @spec fix(Path.t(), String.t() | nil) :: [
          %{change: String.t(), test: String.t(), from: String.t(), to: String.t()}
        ]
  def fix(root, dir \\ nil) do
    dir = dir || Gatehouse.OpenSpec.settings(root)[:root]

    case stale(root, dir) do
      [] ->
        []

      rows ->
        renames = renames(root)

        moved =
          for row <- rows,
              to = follow(renames, row.live, MapSet.new([row.live])),
              to != row.live,
              File.exists?(Path.join(root, to)),
              do: %{change: row.change, test: row.test, from: row.live, to: to, line: row.line}

        if moved != [], do: rewrite(Path.join(root, ledger(dir)), moved)
        Enum.map(moved, &Map.delete(&1, :line))
    end
  end

  defp follow(renames, path, seen) do
    case Map.fetch(renames, path) do
      {:ok, next} ->
        if MapSet.member?(seen, next),
          do: path,
          else: follow(renames, next, MapSet.put(seen, next))

      :error ->
        path
    end
  end

  defp renames(root) do
    {out, 0} =
      System.cmd("git", ~w(log --diff-filter=R --name-status -M --format=), cd: root)

    out
    |> String.split("\n", trim: true)
    |> Enum.reduce(%{}, fn line, acc ->
      case String.split(line, "\t") do
        ["R" <> _, from, to] -> Map.put_new(acc, from, to)
        _ -> acc
      end
    end)
  end

  defp rewrite(file, moved) do
    by_line = Map.new(moved, &{&1.line, &1})

    file
    |> File.read!()
    |> String.split("\n")
    |> Enum.with_index(1)
    |> Enum.map_join("\n", fn {text, line} ->
      case by_line do
        %{^line => row} -> Enum.join([row.change, row.test, row.to], "\t")
        _ -> text
      end
    end)
    |> then(&File.write!(file, &1))
  end
end
