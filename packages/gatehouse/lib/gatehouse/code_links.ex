defmodule Gatehouse.CodeLinks do
  @moduledoc """
  The links between the code of a repository, taken from the compiler
  (`testing/FR-12202`): a compile run through `compile/2`, and a test run,
  leave one `Gatehouse.CodeLinks.Record` per source file beside the
  recorded passes.
  """
  @moduledoc tier: :public

  alias Gatehouse.CodeLinks.Graph
  alias Gatehouse.CodeLinks.Record
  alias Gatehouse.CodeLinks.Runs
  alias Gatehouse.Tests.Settings
  alias Gatehouse.Tests.Store

  @doc "The directory of the records beside the pass store `store`."
  @spec dir(Path.t()) :: Path.t()
  def dir(store), do: Store.beside(store, "code-links")

  @doc """
  The links between the nodes of the node closure `closure`, whose reach
  holds the links of the text, by the records beside the pass store
  (`store:`, else the repository's), with `links:` from elsewhere, each
  `{from, to, source}` in the terms of a record, else the recorded links. With `compile: true` a
  recorded app with a source no record is of, or one that depends on such a
  source, is compiled first; one that does not compile keeps the records it has.
  """
  @spec graph(%Gatehouse.Tests.Closure.Graph{}, keyword()) :: Graph.t()
  def graph(closure, opts) do
    store = opts[:store] || store(closure.root)
    paths = Map.keys(closure.reach.scans) ++ Map.keys(Graph.tested(closure))
    records = if store, do: Record.read(closure.root, dir(store), paths), else: %{}

    records =
      if store && opts[:compile], do: renewed(records, closure, store), else: records

    records = Map.drop(records, opts[:without] || [])
    Graph.build(closure, records, opts[:links] || Runs.links(closure))
  end

  # The records after a compile of each app that has some and has changed. A
  # test tree also holds fixtures that no compile of the app takes.
  defp renewed(records, %{root: root, settings: settings} = closure, store) do
    app = &app(&1, settings, root)
    recorded = for {path, _record} <- records, Path.extname(path) == ".ex", do: path
    apps = MapSet.new(recorded, app)
    dirs = MapSet.new(recorded, &Path.dirname/1)

    lost =
      for {path, _scan} <- closure.reach.scans,
          Path.extname(path) == ".ex",
          not is_map_key(records, path),
          app.(path) in apps,
          Path.dirname(path) in dirs or not Settings.test_tree?(settings, path),
          do: path

    changed = root |> Record.changed(dir(store), lost) |> Enum.map(app)

    lost
    |> Enum.group_by(app)
    |> Map.take(changed)
    |> Task.async_stream(fn {app, paths} -> renew(app, paths, root, store) end,
      max_concurrency: 2,
      timeout: :infinity
    )
    |> Enum.reduce(records, fn {:ok, renewed}, records -> Map.merge(records, renewed) end)
  end

  # The folder of a source is `app_depth` long, also where its project's is shorter.
  defp app(path, settings, root) do
    dir = Settings.app_dir(settings, path)
    if File.regular?(Path.join([root, dir, "mix.exs"])), do: dir, else: Path.dirname(dir)
  end

  # A case template registers with ExUnit once it is loaded and not compiled.
  @load """
  {:ok, _} = Application.ensure_all_started(:ex_unit)
  {:ok, _, _} = Kernel.ParallelCompiler.require(System.argv(), return_diagnostics: true)
  """

  # A source that a compile without the tracer took is up to date to Mix, so
  # it is loaded again for its events.
  defp renew(app, paths, root, store) do
    opts = building(app, root, store)
    read = fn -> Record.read(root, dir(store), paths) end

    case compile(["mix", "compile"], opts) do
      {_out, 0} ->
        records = read.()

        case Enum.reject(paths, &is_map_key(records, &1)) do
          [] ->
            records

          left ->
            files = Enum.map(left, &Path.relative_to(&1, app))
            command = ["mix", "run", "--no-start", "-e", @load | files]

            case compile(command, [{:loads, left} | opts]) do
              {_out, 0} -> :ok
              {out, _status} -> without(app, "load", out)
            end

            read.()
        end

      {out, _status} ->
        without(app, "compile", out)
        read.()
    end
  end

  defp building(app, root, store) do
    cd = Path.join(root, app)
    deps = Path.join(root, "deps")
    shared? = File.dir?(deps) and not File.dir?(Path.join(cd, "deps"))

    env = [
      {"MIX_ENV", "test"},
      {"MIX_DEPS_PATH", if(shared?, do: deps)},
      {"MIX_BUILD_PATH", nil},
      {"MIX_BUILD_ROOT", nil}
    ]

    [root: root, cd: cd, env: env, store: store]
  end

  # A file that does not load leaves the others theirs. Of the helper, which
  # starts what a run needs, only the fixtures are loaded.
  @load_tests ~S"""
  {:ok, _} = Application.ensure_all_started(:ex_unit)
  Application.put_env(:ex_unit, :autorun, false)

  load = fn file ->
    try do
      Code.require_file(file)
    catch
      kind, reason ->
        [why | _] = kind |> Exception.format_banner(reason) |> String.split("\n")
        IO.puts(:stderr, "code links: #{file} does not load: #{why}")
    end
  end

  with {:ok, text} <- File.read("test/test_helper.exs"),
       {:ok, code} <- Code.string_to_quoted(text) do
    code
    |> Macro.prewalker()
    |> Enum.each(fn
      {{:., _, [{:__aliases__, _, [:Code]}, :require_file]}, _, [file, {:__DIR__, _, _}]}
      when is_binary(file) ->
        load.(Path.join("test", file))

      _ ->
        :ok
    end)
  end

  System.argv() |> Task.async_stream(load, ordered: false, timeout: :infinity) |> Stream.run()
  """

  @doc """
  Loads the test files `tests` of `closure`, and the scripts beside them that
  have no record, and runs none, so that each one that loads has a record
  beside `store` (`testing/FR-12278`).
  """
  @spec load(%Gatehouse.Tests.Closure.Graph{}, [Path.t()], Path.t()) :: :ok
  def load(%{root: root, settings: settings} = closure, tests, store) do
    app = &app(&1, settings, root)

    scripts =
      for path <- closure.links.unrecorded,
          Path.extname(path) == ".exs",
          Settings.source?(settings, path),
          do: path

    (scripts ++ tests)
    |> Enum.uniq()
    |> Enum.group_by(app)
    |> Map.take(Enum.map(tests, app))
    |> Task.async_stream(fn {app, files} -> load_app(app, files, building(app, root, store)) end,
      max_concurrency: 2,
      timeout: :infinity
    )
    |> Stream.run()
  end

  defp load_app(app, files, opts) do
    args = Enum.map(files, &Path.relative_to(&1, app))

    with {_, {_out, 0}} <- {"compile", compile(["mix", "compile"], opts)},
         command = ["mix", "run", "--no-start", "-e", @load_tests | args],
         {_, {out, 0}} <- {"load", compile(command, [{:loads, files} | opts])} do
      for "code links: " <> _ = line <- String.split(out, "\n"), do: IO.puts(:stderr, line)
    else
      {what, {out, _status}} -> without(app, what, out)
    end
  end

  defp without(app, what, out) do
    why = out |> String.split("\n", trim: true) |> List.last()
    IO.puts(:stderr, "code links: #{app} does not #{what}: #{why}")
  end

  # A `mix` that is a script of another language is run as it is.
  @traced ~S"""
  tracer=$1; shift
  [ "$tracer" ] || exec "$@"
  mix=$(command -v "$1") && IFS= read -r first < "$mix" 2>/dev/null
  case $first in
    '#!'*elixir*) ;;
    '#!'*) exec "$@" ;;
  esac
  exec elixir -r "$tracer" -S "$@"
  """

  @doc """
  Runs `command`, a `mix` compile, with the tracer loaded and records each
  file it compiled. Returns the output and status of the command, which no
  failure to record changes. `opts`: `root:` the repository, `cd:`, `env:`,
  `store:` the pass store, else the repository's, and `loads:` the files
  the command loads, recorded when it succeeds. A tree outside git
  has no store and is compiled untraced.
  """
  @spec compile([String.t()], keyword()) :: {String.t(), non_neg_integer()}
  def compile(command, opts) do
    root = Path.expand(opts[:root])
    cd = Path.expand(opts[:cd])
    store = opts[:store] || store(root)

    Gatehouse.TempPath.with_path("gatehouse-code-links", fn out ->
      env = [
        {"GATEHOUSE_CODE_LINKS", out},
        {"GATEHOUSE_CODE_LINKS_ROOT", Path.relative_to(root, cd, force: true)}
      ]

      result =
        System.cmd("/bin/sh", ["-c", @traced, "sh", if(store, do: tracer(), else: "") | command],
          cd: cd,
          env: opts[:env] ++ env,
          stderr_to_stdout: true
        )

      loads = if match?({_out, 0}, result), do: opts[:loads] || [], else: []
      if File.regular?(out), do: reporting(fn -> record(out, store, loads) end)

      result
    end)
  end

  @doc """
  Traces the test helper of the run `run` and the scripts the run loads from
  now on, and records each at the end of its suite, with the modules its
  configuration names.
  """
  @spec attach(map()) :: :ok
  def attach(run) do
    reporting(fn ->
      %{root: root, store: store} = run
      [{tracer, _} | _] = Code.compile_file(tracer())
      tracer.start(root)
      %{file: file, config: config} = tracer.facts().project
      [file | config] = Enum.map([file | config], &Path.relative_to(&1, root, force: true))
      Record.configuration(root, dir(store), file, config)
      untraced = helper(Path.expand("test/test_helper.exs"), tracer)

      ExUnit.after_suite(fn _result ->
        reporting(fn ->
          facts = Map.update!(tracer.facts(), :failed, &(untraced ++ &1))
          Record.write(facts, dir(store), :loaded)
        end)
      end)
    end)
  end

  # The helper runs by now, so its code is compiled once more, in a function
  # nothing calls. Returns the helper when that does not give all its links.
  defp helper(path, tracer) do
    with {:ok, text} <- File.read(path) do
      code = Code.string_to_quoted!(text, file: path)
      uncalled = quote(do: fn -> unquote(code) end)
      Code.with_diagnostics(fn -> Code.compile_quoted(uncalled, path) end)
    end

    for {{^path, _from, _kind, {Kernel, {:defmodule, _}}, _line}, _count} <- tracer.facts().events,
        uniq: true,
        do: path
  rescue
    _error -> [path]
  end

  defp store(root) do
    case System.cmd("git", ["rev-parse", "--git-dir"], cd: root, stderr_to_stdout: true) do
      {_dir, 0} -> Store.default(root)
      _outside -> nil
    end
  rescue
    error -> report(error)
  end

  defp record(out, store, loads) do
    out
    |> File.read!()
    |> :erlang.binary_to_term()
    |> Record.write(dir(store), {:compiled, loads})
  end

  defp reporting(fun) do
    fun.()
    :ok
  rescue
    error -> report(error)
  end

  defp report(error) do
    IO.puts(:stderr, "code links: no records: #{Exception.message(error)}")
    nil
  end

  defp tracer, do: Application.app_dir(:gatehouse, "priv/code_links/tracer.ex")
end
