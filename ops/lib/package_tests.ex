defmodule Ops.PackageTests do
  @moduledoc """
  Axonn's checks over a test tree on top of `Gatehouse.Tests.SuiteChecks`:
  what a framework package's tests may name (`testing/FR-006` to `FR-010`)
  and the `:sleep` row of `LagrangeGen.TestHygiene` (`testing/FR-053`),
  each check with one verdict, blocking or reported, that the
  `package_tests` step and its suite both read (`testing/FR-1021`).
  """

  alias Gatehouse.Tests.SuiteChecks

  @packages [
    "packages/lagrange_resource",
    "packages/lagrange_engine",
    "packages/lagrange_kernel",
    "packages/lagrange_billing",
    "packages/lagrange_storage",
    "packages/lagrange_model_access"
  ]
  @verdicts [
    app_refs: :blocking,
    vocabulary: :blocking,
    sleep: :blocking,
    overlap: :blocking,
    sync: :blocking,
    private: :blocking,
    stale: :blocking,
    ceiling: :reported
  ]
  @checks for {check, _} <- @verdicts, check != :ceiling, do: check
  @source_exts ~w(.ex .exs)
  @app_ref ~r/\b(AxonnWeb|AxonnAdminWeb|Axonn\.DataCase|Axonn\.TestSupport|Axonn\.ConnCase)\b|(?<![\w])\.env(?![\w(])/

  @doc "Each check and its verdict, `:blocking` or `:reported`."
  def verdicts, do: @verdicts

  @doc "The checks `findings/2` runs."
  def checks, do: @checks

  @doc """
  Every finding over the package at `dir` as `{check, verdict, finding}`,
  its ceiling only when the run's diff touched it (`touched?`).
  """
  def report(dir, touched?) do
    for {check, verdict} <- @verdicts,
        finding <- check_findings(dir, check, touched?),
        do: {check, verdict, finding}
  end

  defp check_findings(dir, :ceiling, true), do: SuiteChecks.over(dir, SuiteChecks.counts(dir))
  defp check_findings(_dir, :ceiling, false), do: []
  defp check_findings(dir, check, _touched?), do: findings(dir, check)

  @doc "The framework packages present under `root`, relative to it."
  @spec packages(Path.t()) :: [String.t()]
  def packages(root), do: Enum.filter(@packages, &File.dir?(Path.join(root, &1)))

  @doc "Every finding of `check` over `dir/test`, as `%{file, line, detail}` with `file` relative to `dir`."
  @spec findings(Path.t(), atom(), keyword()) :: [SuiteChecks.finding()]
  def findings(dir, check, opts \\ [])

  def findings(dir, :app_refs, _opts), do: line_scan(dir, sources(dir), &app_ref/1)

  def findings(dir, :sleep, _opts) do
    for file <- sources(dir),
        hit <- LagrangeGen.TestHygiene.findings(File.read!(Path.join(dir, file)), [:sleep]),
        do: %{file: file, line: hit.line, detail: "sleeps: use #{hit.instead} #{hit.hint}"}
  end

  def findings(dir, :vocabulary, _opts) do
    ceiling = vocabulary_ceiling(dir)
    declared = declared(dir)

    hits =
      for file <- sources(dir),
          text = without_declared(File.read!(Path.join(dir, file)), declared),
          counts = Ops.FrameworkVocabulary.count(text),
          words = for({word, n} <- Enum.sort(counts), n > 0, do: "#{word} #{n}"),
          words != [],
          do: {file, text, counts, words}

    total = hits |> Enum.flat_map(fn {_, _, counts, _} -> Map.values(counts) end) |> Enum.sum()

    if total > ceiling,
      do:
        for(
          {file, text, _, words} <- hits,
          do: %{file: file, line: first_hit(text), detail: Enum.join(words, ", ")}
        ),
      else: []
  end

  def findings(dir, check, opts), do: SuiteChecks.findings(dir, check, opts)

  defp first_hit(text) do
    text
    |> String.split("\n")
    |> Enum.find_index(fn line ->
      Enum.any?(Ops.FrameworkVocabulary.count(line), &(elem(&1, 1) > 0))
    end)
    |> then(&(&1 && &1 + 1))
  end

  # -- the line scans --------------------------------------------------------

  defp line_scan(dir, files, match) do
    for file <- files,
        {line, n} <- Enum.with_index(lines(dir, file), 1),
        detail = match.(line),
        detail != nil,
        do: %{file: file, line: n, detail: detail}
  end

  defp app_ref(line) do
    case Regex.run(@app_ref, line) do
      [hit | _] -> "names the app: #{hit}"
      nil -> nil
    end
  end

  @declaration [
    ~r/^\s*defmodule\s+([\w.]+)/m,
    ~r/^\s*(?:def|defp|defmacro|defmacrop|defguard|defguardp|defdelegate)\s+([a-z_]\w*[?!]?)/m,
    ~r/^\s*@([a-z_]\w*)\s/m,
    ~r/(?<![:\w]):([a-z_]\w*[?!]?)/,
    ~r/\b([a-z_]\w*[?!]?):(?!:)/,
    ~r/"([a-z_]\w*)"\s*=>/,
    ~r/->>'([a-z_]\w*)'/
  ]
  @stdlib_names ~w(CaptureLog capture_log CaptureIO capture_io named_captures)
  @word_list ~r/~w[(\[]([^)\]]*)[)\]]/
  @cli_flag ~r/(?<![\w-])--[a-z][a-z0-9-]*/
  @identifier ~r/(:|\.|@|")?\b([A-Za-z_][A-Za-z0-9_]*[?!]?)(:(?!:)|\(|")?/

  defp declared(dir) do
    [dir | path_deps(dir)]
    |> Enum.flat_map(fn deps_dir ->
      Gatehouse.SourceCache.once({__MODULE__, :declared, Path.expand(deps_dir)}, &lib_declared/1)
    end)
    |> Kernel.++(@stdlib_names)
    |> MapSet.new()
  end

  # The names `dir`'s lib files declare, split at dots; one listing a run of
  # `Gatehouse.SourceCache.memoized/1` shares between the packages naming `dir`.
  defp lib_declared({__MODULE__, :declared, dir}) do
    dir
    |> Path.join("lib/**/*.{ex,exs}")
    |> Path.wildcard()
    |> Enum.flat_map(fn file ->
      text = File.read!(file)

      words =
        for [list] <- Regex.scan(@word_list, text, capture: :all_but_first),
            do: String.split(list)

      Enum.flat_map(@declaration, &Regex.scan(&1, text, capture: :all_but_first)) ++ words
    end)
    |> List.flatten()
    |> Enum.flat_map(&String.split(&1, "."))
  end

  defp path_deps(dir) do
    case File.read(Path.join(dir, "mix.exs")) do
      {:ok, mix} ->
        for [path] <- Regex.scan(~r/path:\s*"([^"]+)"/, mix, capture: :all_but_first),
            do: Path.expand(path, dir)

      {:error, _} ->
        []
    end
  end

  defp without_declared(text, declared) do
    text =
      Regex.replace(@word_list, text, fn whole, list ->
        kept = list |> String.split() |> Enum.reject(&MapSet.member?(declared, &1))
        breaks = String.duplicate("\n", length(String.split(list, "\n")) - 1)
        String.replace(whole, list, Enum.join(kept, " ") <> breaks)
      end)

    text = Regex.replace(@cli_flag, text, "")

    Regex.replace(@identifier, text, fn whole, pre, name, post ->
      if declared?(declared, name) and identifier?(pre, name, post),
        do: pre <> post,
        else: whole
    end)
  end

  defp declared?(declared, name),
    do:
      MapSet.member?(declared, name) or MapSet.member?(declared, String.trim_trailing(name, "!"))

  defp identifier?("\"", _name, post), do: post == "\""

  defp identifier?(pre, name, post) do
    pre != "" or post in [":", "("] or String.contains?(name, "_") or
      String.upcase(String.first(name)) == String.first(name)
  end

  defp vocabulary_ceiling(dir) do
    root = Path.expand("../..", __DIR__)
    path = Path.join(root, Ops.FrameworkVocabulary.baseline_path())
    rel = Path.relative_to(Path.join(Path.expand(dir), "test"), root)

    with {:ok, text} <- File.read(path),
         {:ok, ceiling} <- Map.fetch(Ops.FrameworkVocabulary.read_paths(text), rel) do
      ceiling
    else
      _ -> 0
    end
  end

  # -- files -----------------------------------------------------------------

  defp sources(dir), do: dir |> files() |> Enum.filter(&(Path.extname(&1) in @source_exts))

  defp files(dir) do
    dir
    |> Path.join("test/**/*")
    |> Path.wildcard(match_dot: true)
    |> Enum.filter(&File.regular?/1)
    |> Enum.map(&Path.relative_to(&1, dir))
    |> Enum.sort()
  end

  defp lines(dir, file), do: dir |> Path.join(file) |> File.read!() |> String.split("\n")
end
