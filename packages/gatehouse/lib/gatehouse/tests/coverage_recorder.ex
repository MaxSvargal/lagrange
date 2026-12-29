defmodule Gatehouse.Tests.CoverageRecorder do
  @moduledoc """
  The ExUnit formatter of a coverage run (`testing/FR-1381`, design.md D2).
  `Gatehouse.Tests.Recorder.attach/0` starts it when `GATEHOUSE_COVERAGE_DIR`
  is set: it cover-compiles the repository's modules, puts every repository
  module already loaded in the app's load set, and adds this formatter.

  The formatter reads the cover totals at each test module's start and
  finish and at the suite's end, feeds them to `Gatehouse.Tests.Coverage.step/3`,
  and at the suite's end writes the VM's part to
  `GATEHOUSE_COVERAGE_DIR/<app>-<os pid>.etf`, the app's slashes as dashes.
  `mix gatehouse.coverage.record` merges the parts.
  """
  use GenServer

  alias Gatehouse.Tests.Coverage

  @start {__MODULE__, :start}

  @doc """
  Cover-compiles every repository module under `root` and adds the formatter,
  its part going to `dir`. A repository module is one whose compiled source
  lies under `root` and outside its `deps/`; the ones loaded before this call
  ran before counting began and go to the load set.
  """
  @spec attach(Path.t(), Path.t()) :: :ok
  def attach(dir, root) do
    loaded = for {mod, _} <- :code.all_loaded(), repository?(mod, root), do: name(mod)
    {:ok, _} = :cover.start()

    for beam <- beams(root), do: :cover.compile_beam(String.to_charlist(beam))

    app = root |> app(File.cwd!())
    :persistent_term.put(@start, dir: dir, root: root, app: app, loaded: loaded)
    formatters = ExUnit.configuration()[:formatters] || [ExUnit.CLIFormatter]
    ExUnit.configure(formatters: formatters ++ [__MODULE__])
    :ok
  end

  @doc "The map of a coverage run: the part each test VM wrote under `dir`, merged."
  @spec assemble(Path.t()) :: %{tests: map(), load: map()}
  def assemble(dir) do
    case Path.wildcard(Path.join(dir, "*.etf")) do
      [] -> Mix.raise("no test VM wrote a coverage part under #{dir}")
      parts -> Coverage.merge(Enum.map(parts, &decode(File.read!(&1))))
    end
  end

  defp decode(part), do: :erlang.binary_to_term(part, [:safe])

  # The cover totals per cover-compiled module, by name without `Elixir.`.
  defp reading do
    case :cover.analyse(:cover.modules(), :calls, :module) do
      {:result, totals, _errors} -> Map.new(totals, fn {mod, calls} -> {name(mod), calls} end)
      _ -> %{}
    end
  end

  @impl GenServer
  def init(opts) do
    opts =
      (opts[:coverage] || :persistent_term.get(@start))
      |> Keyword.validate!([:dir, :root, app: "", loaded: [], reader: &reading/0])

    coverage = Coverage.new(app: opts[:app], reading: opts[:reader].(), loaded: opts[:loaded])
    {:ok, %{opts: opts, coverage: coverage}}
  end

  @impl GenServer
  def handle_cast({:module_started, %ExUnit.TestModule{name: name, file: file}}, state),
    do: {:noreply, step(state, {:module_started, name, relative(state, file)})}

  def handle_cast({:module_finished, %ExUnit.TestModule{name: name, file: file}}, state),
    do: {:noreply, step(state, {:module_finished, name, relative(state, file)})}

  def handle_cast({:suite_finished, _times}, state) do
    state = step(state, :suite_finished)
    write(state)
    {:noreply, state}
  end

  def handle_cast(_event, state), do: {:noreply, state}

  defp step(state, event),
    do: %{state | coverage: Coverage.step(state.coverage, event, state.opts[:reader].())}

  defp write(%{opts: opts, coverage: coverage}) do
    File.mkdir_p!(opts[:dir])
    slug = if opts[:app] == "", do: "root", else: String.replace(opts[:app], "/", "-")
    path = Path.join(opts[:dir], "#{slug}-#{System.pid()}.etf")
    File.write!(path, :erlang.term_to_binary(Coverage.part(coverage)))
  end

  defp relative(state, file), do: Path.relative_to(Path.expand(file), state.opts[:root])

  defp app(root, cwd) do
    case Path.relative_to(Path.expand(cwd), Path.expand(root)) do
      "/" <> _ -> ""
      "." -> ""
      rel -> rel
    end
  end

  # The beams on the code path whose compiled source is the repository's.
  defp beams(root) do
    for dir <- :code.get_path(),
        dir = List.to_string(dir),
        String.starts_with?(dir, Path.expand(root) <> "/"),
        beam <- Path.wildcard(Path.join(dir, "*.beam")),
        source = source(beam),
        repository_source?(source, root),
        do: beam
  end

  defp repository?(mod, root) do
    case :code.which(mod) do
      path when is_list(path) -> repository_source?(source(List.to_string(path)), root)
      _ -> false
    end
  end

  defp source(beam) do
    case :beam_lib.chunks(String.to_charlist(beam), [:compile_info]) do
      {:ok, {_, [compile_info: info]}} -> info |> Keyword.get(:source, ~c"") |> List.to_string()
      _ -> ""
    end
  end

  @doc false
  @spec repository_source?(String.t(), Path.t()) :: boolean()
  def repository_source?(source, root) do
    root = Path.expand(root)

    String.starts_with?(source, root <> "/") and
      not String.starts_with?(source, Path.join(root, "deps") <> "/")
  end

  defp name(mod), do: mod |> Atom.to_string() |> String.replace_prefix("Elixir.", "")
end
