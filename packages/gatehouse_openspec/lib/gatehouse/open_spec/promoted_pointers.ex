defmodule Gatehouse.OpenSpec.PromotedPointers do
  @moduledoc """
  The promotion ledger, `<root>/promoted.tsv`: one `change<TAB>test<TAB>live`
  row per archived contract test (`testing/FR-080`). Its rows whose live test
  is gone, and their repair through git's recorded renames (`testing/FR-023`).
  A live column that points outside the repository names the scenario id its
  test keys instead of a path (`testing/FR-943`); `rekey/3` rewrites such paths.
  An archive writes a change's rows itself (`targets/2`, `record/3`).
  """
  @moduledoc tier: :public

  alias Gatehouse.OpenSpec.{Contract, ScenarioLinks, Tree}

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
  @test_globs ["test/**/*_test.exs", "*/test/**/*_test.exs", "*/*/test/**/*_test.exs"]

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

  @doc "Each test a contract `text` declares under `contract/`, with the scenario ids it grades."
  @spec contract_tests(String.t()) :: [{String.t(), [String.t()]}]
  def contract_tests(text) do
    case Contract.parse(text) do
      {:ok, contract} ->
        contract.scenarios
        |> Enum.filter(&String.starts_with?(&1.test, "contract/"))
        |> Enum.group_by(& &1.test, & &1.id)
        |> Enum.sort()

      {:error, _} ->
        []
    end
  end

  @doc """
  The live test of each contract test the open `change` declares, as
  `{test, live}`: the one its ledger row names, else the suite's test file
  keyed by most of the test's scenarios, else a scenario id an `upstream:`
  test keys. `{:error, message}` names each test with none.
  """
  @spec targets(Path.t(), String.t()) :: {:ok, [{String.t(), String.t()}]} | {:error, String.t()}
  def targets(root, change) do
    settings = Gatehouse.OpenSpec.settings(root)
    yaml = Path.join([root, Tree.changes_dir(settings[:root]), change, "contract.yaml"])
    tests = if File.regular?(yaml), do: contract_tests(File.read!(yaml)), else: []
    recorded = for row <- of_change(root, settings[:root], change), into: %{}, do: {row.test, row}
    unrecorded = for {test, ids} <- tests, not is_map_key(recorded, test), id <- ids, do: id
    roots = [root | Enum.map(settings[:upstream], &Path.expand(&1, root))]

    links =
      if unrecorded == [],
        do: [],
        else: Enum.map(roots, &ScenarioLinks.linking_tests(&1, unrecorded))

    found = for {test, ids} <- tests, do: {test, ids, live(root, recorded[test], ids, links)}

    case for {test, ids, nil} <- found, do: "#{test} (#{Enum.join(ids, ", ")})" do
      [] ->
        {:ok, for({test, _ids, live} <- found, do: {test, live})}

      missing ->
        {:error,
         "#{change}: no live test grades #{Enum.join(missing, "; ")}. An archived contract test " <>
           "stops running: copy each into the suite with its `@tag scenario:` ids, make it pass, then archive again"}
    end
  end

  defp live(root, %{live: live}, _ids, _links),
    do: if(id?(live) or File.regular?(Path.join(root, live)), do: live)

  defp live(_root, nil, ids, [own | upstream]) do
    files = for id <- ids, {file, _line} <- Enum.uniq_by(own[id], &elem(&1, 0)), do: file

    case files |> Enum.frequencies() |> Enum.sort_by(fn {file, n} -> {-n, file} end) do
      [{file, _} | _] -> file
      [] -> Enum.find(ids, fn id -> Enum.any?(upstream, &(&1[id] != [])) end)
    end
  end

  @doc """
  Writes the ledger rows of `change`, archived as the directory `archived`,
  sorted among the others, and deletes the `contract/` files they account for.
  """
  @spec record(Path.t(), String.t(), [{String.t(), String.t()}]) :: :ok
  def record(_root, _archived, []), do: :ok

  def record(root, archived, targets) do
    dir = Gatehouse.OpenSpec.settings(root)[:root]
    file = Path.join(root, ledger(dir))
    text = if File.exists?(file), do: File.read!(file), else: "# change\ttest\tlive\n"
    <<_date::binary-size(11), change::binary>> = archived
    stale = MapSet.new(of_change(root, dir, change, archived), & &1.line)

    kept =
      for {line, n} <- text |> String.split("\n") |> Enum.with_index(1),
          line != "" and not MapSet.member?(stale, n),
          do: line

    {comments, rows} = Enum.split_with(kept, &String.starts_with?(&1, "#"))
    added = for {test, live} <- targets, do: Enum.join([archived, test, live], "\t")
    File.write!(file, Enum.map_join(comments ++ Enum.sort(rows ++ added), &(&1 <> "\n")))

    archived = Path.join([Tree.changes_dir(dir), "archive", archived])

    drop(
      root,
      Path.join(archived, "contract"),
      for({t, _} <- targets, do: Path.join(archived, t))
    )
  end

  # A test file the contract does not declare has no row, so it stays for the check to name.
  defp drop(root, contract, tests) do
    files = Gatehouse.SourceRules.listed(root, contract <> "/**/*_test.exs", excluded: true)

    if files -- tests == [],
      do: File.rm_rf!(Path.join(root, contract)),
      else: Enum.each(tests, &File.rm(Path.join(root, &1)))

    :ok
  end

  # The rows of `change` a hand wrote before its archive: under the name the
  # archive just made, or one no directory has.
  defp of_change(root, dir, change, archived \\ nil) do
    archive = Path.join([root, Tree.changes_dir(dir), "archive"])

    for %{} = row <- read(root, dir),
        Regex.match?(~r/\A\d{4}-\d{2}-\d{2}-#{Regex.escape(change)}\z/, row.change),
        row.change == archived or not File.dir?(Path.join(archive, row.change)),
        do: row
  end

  defp contract_ids(root, dir, row) do
    path =
      Path.join([
        root,
        Tree.changes_dir(dir),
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
