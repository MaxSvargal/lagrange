defmodule Gatehouse.Tests.CoverageRecorder do
  @moduledoc """
  The ExUnit formatter of a coverage run (`testing/FR-1381`, design.md D2).
  `Gatehouse.Tests.Recorder.attach/0` starts it when `GATEHOUSE_COVERAGE_DIR`
  is set: it cover-compiles the repository's modules, puts every repository
  module already loaded in the app's load set, and adds this formatter.

  On a test module's start or finish or the suite's end the formatter reads
  the cover totals, then takes the events already queued, and feeds both to
  `Gatehouse.Tests.Coverage.step/3`: ExUnit casts its events, so tests run on
  while it reads. At the suite's end it writes the VM's part to
  `GATEHOUSE_COVERAGE_DIR/<app>-<os pid>.etf`, the app's slashes as dashes.
  `mix gatehouse.coverage.record` merges the parts.
  """
  use GenServer

  alias Gatehouse.Tests.Coverage

  @start {__MODULE__, :start}
  # Run at every event, so counting them would credit every test file with them.
  @own [Coverage, __MODULE__]

  @doc """
  Cover-compiles every repository module under `root` and adds the formatter,
  its part going to `dir`. A repository module is one whose compiled source
  lies under `root` and outside its `deps/`; the ones loaded before this call
  ran before counting began and go to the load set, as do the recorder's own,
  which are never counted. With a file `modules` in `dir`, only the modules it
  names, one a line, are compiled and counted.
  """
  @spec attach(Path.t(), Path.t()) :: :ok
  def attach(dir, root) do
    {beams, loaded} = plan(root, asked(dir))
    {:ok, _} = :cover.start()

    for beam <- beams, do: :cover.compile_beam(String.to_charlist(beam))

    app = root |> app(File.cwd!())
    :persistent_term.put(@start, dir: dir, root: root, app: app, loaded: loaded)
    formatters = ExUnit.configuration()[:formatters] || [ExUnit.CLIFormatter]
    ExUnit.configure(formatters: formatters ++ [__MODULE__])
    :ok
  end

  @doc """
  The beams `attach/2` counts, those of the modules `asked` when it is a list,
  and the modules it puts in the load set.
  """
  @spec plan(Path.t(), [String.t()] | nil) :: {[String.t()], [String.t()]}
  def plan(root, asked \\ nil) do
    loaded = for {mod, _} <- :code.all_loaded(), repository?(mod, root), do: name(mod)
    own = Enum.map(@own, &Atom.to_string/1)

    counted? = fn beam ->
      module = Path.basename(beam, ".beam")

      module not in own and
        (asked == nil or String.replace_prefix(module, "Elixir.", "") in asked)
    end

    {Enum.filter(beams(root), counted?), Enum.uniq(Enum.map(@own, &name/1) ++ loaded)}
  end

  @doc "Has the coverage run that writes to `dir` count only `modules`."
  @spec ask(Path.t(), [String.t()]) :: :ok
  def ask(dir, modules), do: File.write!(Path.join(dir, "modules"), Enum.join(modules, "\n"))

  defp asked(dir) do
    case File.read(Path.join(dir, "modules")) do
      {:ok, names} -> String.split(names, "\n", trim: true)
      {:error, _reason} -> nil
    end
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
  def handle_cast(cast, state) do
    case event(cast, state) do
      nil -> {:noreply, state}
      event -> {:noreply, record(event, state)}
    end
  end

  defp record(event, state) do
    reading = state.opts[:reader].()
    events = [event | queued(state)]
    state = %{state | coverage: Coverage.step(state.coverage, events, reading)}

    # A suite that finished while the reading was taken is read once more.
    cond do
      :suite_finished not in events -> state
      event == :suite_finished -> write(state)
      true -> record(:suite_finished, state)
    end
  end

  defp queued(state) do
    receive do
      {:"$gen_cast", cast} -> List.wrap(event(cast, state)) ++ queued(state)
    after
      0 -> []
    end
  end

  defp event({kind, %ExUnit.TestModule{name: name, file: file}}, state)
       when kind in [:module_started, :module_finished],
       do: {kind, name, relative(state, file)}

  defp event({:suite_finished, _times}, _state), do: :suite_finished
  defp event(_cast, _state), do: nil

  defp write(%{opts: opts, coverage: coverage} = state) do
    File.mkdir_p!(opts[:dir])
    slug = if opts[:app] == "", do: "root", else: String.replace(opts[:app], "/", "-")
    path = Path.join(opts[:dir], "#{slug}-#{System.pid()}.etf")
    File.write!(path, :erlang.term_to_binary(Coverage.part(coverage)))
    state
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
