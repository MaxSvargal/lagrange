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
  alias Gatehouse.Tests.Store

  @doc "The directory of the records beside the pass store `store`."
  @spec dir(Path.t()) :: Path.t()
  def dir(store), do: Store.beside(store, "code-links")

  @doc """
  The links between the nodes of the node closure `closure`, by the records
  beside the pass store (`store:`, else the repository's), with `links:` from
  elsewhere, each `{from, to, source}` in the terms of a record.
  """
  @spec graph(%Gatehouse.Tests.Closure.Graph{}, keyword()) :: Graph.t()
  def graph(closure, opts) do
    store = opts[:store] || Store.default(closure.root)
    projects = for test <- closure.tests, uniq: true, do: Graph.project(closure, test)
    paths = Map.keys(closure.reach.scans) ++ projects
    Graph.build(closure, Record.read(closure.root, dir(store), paths), opts[:links] || [])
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
  and `store:` the pass store, else the repository's. A tree outside git
  has none and is compiled untraced.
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

      if File.regular?(out), do: reporting(fn -> record(out, store) end)

      result
    end)
  end

  @doc """
  Traces the scripts the test run `run` loads from now on, and records each
  at the end of its suite, with the modules its configuration names.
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

      ExUnit.after_suite(fn _result ->
        reporting(fn -> Record.write(tracer.facts(), dir(store), :loaded) end)
      end)
    end)
  end

  defp store(root) do
    case System.cmd("git", ["rev-parse", "--git-dir"], cd: root, stderr_to_stdout: true) do
      {_dir, 0} -> Store.default(root)
      _outside -> nil
    end
  rescue
    error -> report(error)
  end

  defp record(out, store),
    do: out |> File.read!() |> :erlang.binary_to_term() |> Record.write(dir(store), :compiled)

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
