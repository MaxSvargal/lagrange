defmodule Gatehouse.Sobelow do
  @moduledoc """
  Scans each project from the project root, which needs `:sobelow` in the
  root's dependencies or an umbrella app's. The projects are the Mix projects
  under the globs of `sobelow: [projects:]` in `.gatehouse.exs`; none scans
  nothing.

  A finding at medium confidence or above fails the project unless a row of
  its `.sobelow-skips.tsv` names the finding's check, its file and the trimmed
  text of its flagged line, with a reason (`testing/FR-946`). Moving the code
  keeps the skip; editing the flagged line ends it. The table's columns are
  `check`, `file` (from the project root), `line_text` and `reason`, under a
  header row. A non-empty `.sobelow-skips`, sobelow's own fingerprints tied to
  line numbers, fails the project until `mix gatehouse.sobelow.migrate` moves it.
  On a diff the step scans only the changed projects (`plan/2`).
  """

  alias Gatehouse.Config

  @table ".sobelow-skips.tsv"
  @header "check\tfile\tline_text\treason"
  @retired ".sobelow-skips"
  @notes "SOBELOW-SKIPS.md"
  @cap 4
  @unscanned ~w(test deps _build)

  @type finding :: %{check: String.t(), file: Path.t(), line: non_neg_integer(), text: String.t()}
  @type row :: %{check: String.t(), file: Path.t(), line_text: String.t(), reason: String.t()}

  @doc """
  The step's plan for the `changed` paths (`gates/FR-006`): `:skip` when no
  project changed, `{:run, ["--project", dir, ...]}` for at most
  `sobelow: [precommit_cap:]` (4 when unset), else `{:warn, text}` naming
  them and `mix prepush`, which scans every project; a cap of `0` defers
  every one. A project changes when a changed path lies under it, outside
  its `test/`, `deps/` and `_build/`.
  """
  @spec plan([Path.t()], Path.t()) :: :skip | {:run, [String.t()]} | {:warn, String.t()}
  def plan(changed, root \\ Config.root()) do
    cap = Keyword.get(Config.section(:sobelow, root), :precommit_cap, @cap)

    changed_projects =
      for dir <- projects(root),
          project = Path.relative_to(dir, root),
          Enum.any?(changed, &changes?(project, &1)),
          do: project

    case changed_projects do
      [] ->
        :skip

      projects when length(projects) <= cap ->
        {:run, Enum.flat_map(projects, &["--project", &1])}

      projects ->
        {:warn,
         "#{length(projects)} changed projects, over the precommit cap of #{cap}, " <>
           "left to `mix prepush`: #{Enum.join(projects, ", ")}"}
    end
  end

  defp changes?(".", path), do: scanned?(path)

  defp changes?(project, path),
    do:
      String.starts_with?(path, project <> "/") and
        scanned?(String.replace_prefix(path, project <> "/", ""))

  defp scanned?(path), do: hd(Path.split(path)) not in @unscanned

  @doc """
  Runs the scans side by side and raises with the problems of each project
  that has any. Each `--project DIR` in `argv` keeps the scan to that project;
  none scans every one. `scan` judges one project, `scan/3` by default.
  When every project passed on its hash it starts no scan and returns
  `:earlier` (`testing/FR-1306`).
  """
  @spec run([String.t()], Path.t(), (Path.t(), Path.t(), [String.t()] -> [String.t()])) ::
          :ok | :earlier
  def run(argv, root \\ Config.root(), scan \\ &scan/3) do
    {only, argv} = only(argv, [], [])

    projects =
      for dir <- projects(root),
          project = Path.relative_to(dir, root),
          only == [] or project in only,
          do: project

    {due, keys} = Gatehouse.ProjectKey.split(root, "sobelow", projects, key_opts(root, argv))

    if projects != [] and due == [], do: :earlier, else: scan_due(due, keys, root, argv, scan)
  end

  defp scan_due(due, keys, root, argv, scan) do
    results =
      Gatehouse.Tests.Lanes.side_by_side(due, "sobelow", fn project ->
        {project, scan.(Path.join(root, project), root, argv)}
      end)

    Gatehouse.ProjectKey.record(root, for({project, []} <- results, do: project), keys)

    failures =
      for {project, [_ | _] = problems} <- results,
          do: "#{project}:\n" <> Enum.join(problems, "\n")

    case failures do
      [] -> Mix.shell().info("sobelow: #{length(due)} projects clean")
      reports -> Mix.raise("sobelow report:\n" <> Enum.join(reports, "\n"))
    end
  end

  # testing/FR-1125: a project's own files outside `test/`, `deps/` and
  # `_build/` (its skips table among them), the step's settings, the tool's
  # lock row and the code that judges; Sobelow reads no dependency.
  defp key_opts(root, argv) do
    [
      deps: :none,
      salt: [
        inspect(Config.section(:sobelow, root)),
        Enum.join(argv, " "),
        lock_row(root, "sobelow"),
        inspect(__MODULE__.module_info(:md5)),
        inspect(Gatehouse.ProjectKey.module_info(:md5))
      ]
    ]
  end

  @doc false
  # The line of the root `mix.lock` that pins `dep`, empty when none does.
  @spec lock_row(Path.t(), String.t()) :: String.t()
  def lock_row(root, dep) do
    case File.read(Path.join(root, "mix.lock")) do
      {:ok, lock} ->
        lock |> String.split("\n") |> Enum.find("", &String.contains?(&1, ~s("#{dep}":)))

      {:error, _} ->
        ""
    end
  end

  defp only(["--project", dir | rest], only, argv), do: only(rest, [dir | only], argv)
  defp only([arg | rest], only, argv), do: only(rest, only, [arg | argv])
  defp only([], only, argv), do: {only, Enum.reverse(argv)}

  # One project's problems: a retired skip file, a failed scan, or findings no row skips.
  @doc false
  @spec scan(Path.t(), Path.t(), [String.t()]) :: [String.t()]
  def scan(dir, root, argv) do
    if retired?(dir) do
      [
        "#{@retired} keys skips by line number; " <>
          "run `mix gatehouse.sobelow.migrate` to move them to #{@table}"
      ]
    else
      sobelow(dir, root, argv)
    end
  end

  defp retired?(dir) do
    case File.read(Path.join(dir, @retired)) do
      {:ok, text} -> String.trim(text) != ""
      {:error, _} -> false
    end
  end

  defp sobelow(dir, root, argv) do
    out =
      Path.join(
        System.tmp_dir!(),
        "gatehouse-sobelow-#{System.pid()}-#{System.unique_integer([:positive])}"
      )

    args = ["sobelow", "--format", "json", "--out", out, "--root", dir, "--threshold", "medium"]

    try do
      case System.cmd("mix", args ++ argv, cd: root, stderr_to_stdout: true) do
        {_output, 0} -> review(dir, File.read!(out), root)
        {output, status} -> ["mix sobelow exited #{status}:\n#{output}"]
      end
    after
      File.rm(out)
    end
  end

  # The problems of sobelow's JSON report `json` for the project `dir`: rows
  # of its table without a reason, and findings no row skips. A finding's file
  # is read from `root`, where sobelow ran, or as sobelow writes an absolute one.
  @doc false
  @spec review(Path.t(), String.t(), Path.t()) :: [String.t()]
  def review(dir, json, root) do
    {rows, problems} = table(dir)
    skipped = MapSet.new(rows, &{&1.check, &1.file, &1.line_text})

    unskipped =
      for finding <- findings(JSON.decode!(json), dir, root),
          not MapSet.member?(skipped, {finding.check, finding.file, finding.text}),
          do: "#{finding.check} at #{finding.file}:#{finding.line}: `#{finding.text}`"

    problems ++ unskipped
  end

  defp findings(report, dir, root) do
    for confidence <- ["high_confidence", "medium_confidence"],
        finding <- get_in(report, ["findings", confidence]) || [] do
      file = project_file(finding["file"], dir, root)
      line = finding["line"] || 0
      %{check: check(finding["type"]), file: file, line: line, text: line_text(dir, file, line)}
    end
  end

  # ⚠️ sobelow names a file under an absolute --root without its leading slash.
  defp project_file(file, dir, root) do
    bare = dir |> Path.expand() |> String.trim_leading("/")
    absolute = if String.starts_with?(file, bare), do: "/" <> file, else: Path.expand(file, root)
    Path.relative_to(absolute, dir)
  end

  defp check(type), do: type |> String.split(":", parts: 2) |> hd() |> String.trim()

  defp line_text(dir, file, line) when is_integer(line) and line > 0 do
    case File.read(Path.join(dir, file)) do
      {:ok, text} -> text |> String.split("\n") |> Enum.at(line - 1, "") |> String.trim()
      {:error, _} -> ""
    end
  end

  defp line_text(_dir, _file, _line), do: ""

  defp table(dir) do
    lines =
      case File.read(Path.join(dir, @table)) do
        {:ok, text} -> text |> String.split("\n") |> Enum.with_index(1)
        {:error, _} -> []
      end

    {rows, problems} =
      lines
      |> Enum.reject(fn {line, _n} -> line == @header or String.trim(line) == "" end)
      |> Enum.map(fn {line, n} -> row(line, n) end)
      |> Enum.unzip()

    {List.flatten(rows), List.flatten(problems)}
  end

  defp row(line, n) do
    case String.split(line, "\t") do
      [check, file, text, reason] ->
        row = %{check: check, file: file, line_text: text, reason: String.trim(reason)}

        if row.reason == "",
          do: {[row], ["#{@table}:#{n} skips #{check} in #{file} with no reason"]},
          else: {[row], []}

      _ ->
        {[], ["#{@table}:#{n} is not four tab-separated columns"]}
    end
  end

  # Moves each project's `.sobelow-skips` into its `.sobelow-skips.tsv`: a
  # row's file and line number give the line's text, and its reason is the
  # cell of the project's `SOBELOW-SKIPS.md` row naming `file:line`, else
  # empty, for a person to write. Rows already in the table are kept once.
  # Returns each migrated project with the rows it added.
  @doc false
  @spec migrate(Path.t()) :: [{Path.t(), non_neg_integer()}]
  def migrate(root \\ Config.root()) do
    for dir <- projects(root), File.regular?(Path.join(dir, @retired)) do
      {rows, _problems} = table(dir)
      known = MapSet.new(rows, &{&1.check, &1.file, &1.line_text})
      notes = notes(dir)

      added =
        dir
        |> Path.join(@retired)
        |> File.read!()
        |> String.split("\n", trim: true)
        |> Enum.map(&old_row(dir, &1, notes))
        |> Enum.uniq_by(&{&1.check, &1.file, &1.line_text})
        |> Enum.reject(&MapSet.member?(known, {&1.check, &1.file, &1.line_text}))

      lines =
        for row <- rows ++ added,
            do: Enum.join([row.check, row.file, row.line_text, row.reason], "\t")

      File.write!(Path.join(dir, @table), Enum.join([@header | lines], "\n") <> "\n")
      File.rm!(Path.join(dir, @retired))
      {Path.relative_to(dir, root), length(added)}
    end
  end

  defp old_row(dir, line, notes) do
    case Regex.run(~r/^(.*),([^,]+):(\d+),[0-9A-Fa-f]+$/, String.trim(line)) do
      [_, type, file, n] ->
        n = String.to_integer(n)
        text = line_text(dir, file, n)

        if text == "",
          do: Mix.raise("#{dir}/#{@retired}: #{file}:#{n} has no line to key the skip by"),
          else: %{
            check: check(type),
            file: file,
            line_text: text,
            reason: Map.get(notes, {file, n}, "")
          }

      nil ->
        Mix.raise("#{dir}/#{@retired}: cannot read the row #{inspect(line)}")
    end
  end

  defp notes(dir) do
    case File.read(Path.join(dir, @notes)) do
      {:ok, text} ->
        for line <- String.split(text, "\n"),
            String.starts_with?(line, "|"),
            cells = line |> String.trim() |> String.trim("|") |> String.split("|"),
            length(cells) >= 3,
            [_, file, n] <- [Regex.run(~r/`?([^`\s]+):(\d+)`?/, Enum.at(cells, 1))],
            into: %{},
            do: {{file, String.to_integer(n)}, cells |> List.last() |> one_line()}

      {:error, _} ->
        %{}
    end
  end

  defp one_line(text), do: text |> String.replace(~r/\s+/, " ") |> String.trim()

  defp projects(root) do
    for glob <- List.wrap(Keyword.get(Config.section(:sobelow, root), :projects, [])),
        mix <- Path.wildcard(Path.join([root, glob, "mix.exs"])),
        uniq: true,
        do: Path.dirname(mix)
  end
end
