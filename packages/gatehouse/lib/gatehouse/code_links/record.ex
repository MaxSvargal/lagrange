defmodule Gatehouse.CodeLinks.Record do
  @moduledoc """
  What the compiler found in one source file (`testing/FR-12202`): its
  modules with their functions, behaviours and finders, and its links. A record is a
  file whose name is its key: the format, the Elixir and OTP versions, the
  lock and the source file, then the paths in `deps`, then what they hold, then
  the record itself: builds that differ in what they load leave one each, and a
  reader gets the modules and links of all that hold.
  """

  alias Gatehouse.CodeLinks.{Bytecode, Definitions}
  alias Gatehouse.RawFile

  @format 3

  @enforce_keys [:file]
  defstruct [:file, deps: [], modules: [], links: []]

  @typedoc "`{nil, :body}` is code outside a module, `{:application, app}` a configuration."
  @type from :: {module() | nil, {atom(), arity()} | :body} | {:application, atom()}
  @typedoc """
  `:name` is a module named as a value, `:find` a call whose one argument is
  the literal query of a finder (`testing/FR-12204`).
  """
  @type link ::
          {from(), :call | :macro, {module(), {atom(), arity()}}, non_neg_integer() | nil}
          | {from(), :struct, {module(), :body}, non_neg_integer() | nil}
          | {from(), :name, {module(), :all}, non_neg_integer() | nil}
          | {from(), :find, {module(), {atom(), query()}}, non_neg_integer() | nil}
  @type query :: {:behaviour, module()} | {:exports, {atom(), arity()}}
  @typedoc """
  `deps` are the files `file` depends on at compile time; of a file it only
  imports functions from, the public functions count.
  """
  @type t :: %__MODULE__{
          file: Path.t(),
          deps: [{Path.t(), :content | :functions}],
          modules: [
            %{
              name: module(),
              functions: [{:def | :defp | :defmacro | :defmacrop, atom(), arity()}],
              behaviours: [module()],
              finders: [{atom(), arity()}]
            }
          ],
          links: [link()]
        }

  @doc """
  Writes into `dir` the record of each file in the tracer's `facts`: for
  `{:compiled, again}` the files of the builds the traced compile wrote, with
  the files `again`, sources or scripts, that it loaded, for `:loaded` the
  scripts a test run loaded, which no build holds.
  """
  @spec write(map(), Path.t(), {:compiled, [Path.t()]} | :loaded) :: :ok
  def write(facts, dir, scope) do
    root = facts.root
    built = built(facts)
    events = Enum.group_by(facts.events, fn {event, _} -> rel(elem(event, 0), root) end)
    modules = Enum.group_by(facts.modules, &rel(elem(&1, 0), root), &{elem(&1, 1), elem(&1, 2)})
    failed = MapSet.new(facts.failed, &rel(&1, root))

    loaded =
      for path <- facts.loaded,
          file = rel(path, root),
          not is_map_key(built, file),
          into: %{},
          do: {file, loaded(Map.get(events, file, []), Map.get(modules, file, []), facts.started)}

    sources = Map.merge(loaded, built)
    config = Enum.map(facts.project.config, &rel(&1, root))
    late = late(sources, for(path <- config, do: {path, nil, facts.started - 1}), root)

    files =
      case scope do
        :loaded ->
          Map.keys(loaded)

        {:compiled, again} ->
          for({file, %{fresh?: fresh?}} <- built, fresh? or file in again, do: file) ++
            for file <- Map.keys(loaded), file in again, do: file
      end

    records =
      for file <- files,
          file not in failed,
          file not in late,
          traced = Map.get(modules, file, []),
          created = created(file, sources[file], traced, Map.get(events, file, []), root),
          # A load that stopped leaves the events of a source without its modules.
          sources[file].modules -- Enum.map(traced ++ created, &elem(&1, 0)) == [],
          record = record(file, traced ++ created, Map.get(events, file, [])),
          portable?(record, root),
          into: %{},
          do: {file, record}

    owners =
      for {file, source} <- sources, module <- source.modules, into: %{}, do: {module, file}

    Enum.reduce(records, state(root, dir, records), fn {file, record}, state ->
      held = held(file, sources, owners, config)

      if Enum.any?(held, &(&1 in late)) do
        state
      else
        imported = imported(Map.get(events, file, []), owners) -- [file | held]
        {imports, state} = Enum.map_reduce(imported, state, &import_dep/2)
        put(%{record | deps: Enum.sort(Enum.map(held, &{&1, :content}) ++ imports)}, dir, state)
      end
    end)

    :ok
  end

  @doc """
  Writes into `dir`, as the record of the project file `file`, the modules
  the environment of each loaded application names; `deps` are the
  configuration files. No other value of a configuration is kept.
  """
  @spec configuration(Path.t(), Path.t(), Path.t(), [Path.t()]) :: :ok
  def configuration(root, dir, file, deps) do
    links =
      for {app, _description, _version} <- Application.loaded_applications(),
          module <- app |> Application.get_all_env() |> Definitions.modules(),
          do: {{:application, app}, :name, {module, :all}, nil}

    record = %__MODULE__{
      file: file,
      deps: deps |> Enum.sort() |> Enum.map(&{&1, :content}),
      links: Enum.uniq(links)
    }

    put(record, dir, state(root, dir, %{}))
    :ok
  end

  @doc "The records in `dir` whose keys hold for the tree at `root`, by path. A path with none is absent."
  @spec read(Path.t(), Path.t(), [Path.t()]) :: %{Path.t() => t()}
  def read(root, dir, paths) do
    state = state(root, dir, %{})
    state = %{state | contents: at_once(paths, &content(root, &1))}
    names = Enum.flat_map(paths, &Map.get(state.names, head(&1, state), []))
    state = %{state | stored: at_once(names, &outline(stored(Path.join(dir, &1))))}

    {found, _state} =
      Enum.flat_map_reduce(paths, state, fn path, state ->
        {found, state} = find(path, state)
        {if(found, do: [{path, found.names}], else: []), state}
      end)

    # Records nothing reads are pruned by their age.
    found
    |> at_once(fn {_path, names} ->
      files = Enum.map(names, &Path.join(dir, &1))
      Enum.each(files, &RawFile.touch/1)
      files |> Enum.map(&stored/1) |> joined()
    end)
    |> Map.new(fn {{path, _names}, record} -> {path, record} end)
  end

  defp at_once(keys, fun) do
    keys
    |> Enum.chunk_every(50)
    |> Task.async_stream(&for(key <- &1, do: {key, fun.(key)}),
      ordered: false,
      timeout: :infinity
    )
    |> Enum.reduce(%{}, fn {:ok, pairs}, found -> Enum.into(pairs, found) end)
  end

  @doc """
  Those of `paths` whose text no record in `dir` is of, and those with a
  record that depends on one of them.
  """
  @spec changed(Path.t(), Path.t(), [Path.t()]) :: [Path.t()]
  def changed(root, dir, paths) do
    state = state(root, dir, %{})
    names = Map.new(paths, &{&1, Map.get(state.names, head(&1, state), [])})
    changed = for {path, []} <- names, do: path

    changed ++
      for {path, names} <- names,
          Enum.any?(names, fn name ->
            Enum.any?(load(name, state).deps, &(elem(&1, 0) in changed))
          end),
          do: path
  end

  # Another checkout reads the record under the same key.
  defp portable?(record, root),
    do: :binary.match(:erlang.term_to_binary(record), root) == :nomatch

  # The compiler traces no module that `Module.create/3` makes at a location:
  # its bytecode holds its definitions. A module the source writes itself, or
  # one with events, is of a load that stopped.
  defp created(file, source, traced, events, root) do
    begun = for {{_, {module, _}, _, _, _}, _} <- events, into: MapSet.new(), do: module

    for module <- source.modules,
        not List.keymember?(traced, module, 0) and module not in begun,
        not written?(module, traced, Path.join(root, file)),
        {:ok, beam} <- [File.read(Path.join(source.ebin, "#{module}.beam"))],
        chunk = Bytecode.chunk(beam),
        do: {module, chunk}
  end

  # The source writes the last name of `module` more often than it was traced.
  defp written?(module, traced, path) do
    name = last_name(module)
    writes = ~r/defmodule\s+(?:[\w.]+\.)?#{Regex.escape(name)}(?![\w.])/
    written = writes |> Regex.scan(File.read!(path)) |> length()
    written > Enum.count(traced, fn {module, _chunk} -> last_name(module) == name end)
  end

  defp last_name(module), do: module |> Atom.to_string() |> String.split(".") |> List.last()

  defp record(_file, [], []), do: nil

  defp record(file, modules, events) do
    decoded = for {module, chunk} <- Enum.sort(modules), do: {module, Bytecode.decode(chunk)}

    unless List.keymember?(decoded, nil, 1) do
      by_module = Enum.group_by(events, fn {{_file, {module, _}, _, _, _}, _} -> module end)
      {inside, outside} = Map.split(by_module, Enum.map(decoded, &elem(&1, 0)))

      links =
        for {module, map} <- decoded,
            link <- Definitions.links(module, map, Map.get(inside, module, [])),
            do: link

      outside = outside |> Map.values() |> Enum.concat() |> Definitions.body_links({nil, :body})

      %__MODULE__{
        file: file,
        modules: for({module, map} <- decoded, do: Definitions.module(module, map)),
        links: Enum.sort(Enum.uniq(outside ++ links))
      }
    end
  end

  # Mix's own record of what each source of a build depends on. A traced
  # compile wrote a manifest that is no older than its start.
  defp built(%{project: project, root: root, started: started}) do
    for {app, dir} <- project.apps,
        manifest = Path.join([project.build, "lib", "#{app}", ".mix/compile.elixir"]),
        {:ok, %{mtime: written}} <- [File.stat(manifest, time: :posix)],
        {_modules, sources} = Mix.Compilers.Elixir.read_manifest(manifest),
        {path, source} <- sources,
        into: %{} do
      {:source, size, _mtime, digest, compile, _export, runtime, env, external, _, _, modules} =
        source

      {path |> Path.expand(dir) |> rel(root),
       %{
         compile: compile,
         refs: compile ++ runtime,
         configured?: env != [],
         external:
           for(
             {path, {_mtime, size}, digest} <- external,
             do: {path |> Path.expand(dir) |> rel(root), {size, digest}}
           ),
         modules: modules,
         ebin: Path.join([project.build, "lib", "#{app}", "ebin"]),
         fresh?: written >= started,
         started: max(written, started),
         stamp: {size, digest}
       }}
    end
  end

  # A script is expanded whole before it runs: with no module in it, no
  # function it calls changes its links.
  defp loaded(events, modules, started) do
    compile =
      for {{_, {_, from}, kind, {module, _}, _}, _} <- events,
          kind in [:remote_macro, :imported_macro] or
            (modules != [] and from == :body and
               kind in [:remote_function, :imported_function]),
          uniq: true,
          do: module

    %{
      compile: compile,
      refs: Enum.uniq(for {{_, _, _, to, _}, _} <- events, do: target(to)),
      configured?: Enum.any?(events, &match?({{_, _, :compile_env, _, _}, _}, &1)),
      external: [],
      modules: for({module, _} <- modules, do: module),
      started: started,
      stamp: nil
    }
  end

  defp target({module, _function}), do: module
  defp target(module), do: module

  # What Mix compiles a file again for: the modules it runs at compile time
  # and all they reach, with the files and configuration those read.
  defp held(file, sources, owners, config) do
    reached = reach(sources[file].compile, MapSet.new(), sources, owners)

    for path <- [file | MapSet.to_list(reached)],
        source = sources[path],
        held <-
          [path | Enum.map(source.external, &elem(&1, 0))] ++
            if(source.configured?, do: config, else: []),
        held != file,
        uniq: true,
        do: held
  end

  defp reach(modules, seen, sources, owners) do
    Enum.reduce(modules, seen, fn module, seen ->
      case owners do
        %{^module => path} ->
          if path in seen,
            do: seen,
            else: reach(sources[path].refs, MapSet.put(seen, path), sources, owners)

        _ ->
          seen
      end
    end)
  end

  defp imported(events, owners) do
    for {{_, _, :import, module, _}, _} <- events,
        path = owners[module],
        uniq: true,
        do: path
  end

  defp import_dep(path, state) do
    {record, state} = find(path, state)
    {{path, if(record, do: :functions, else: :content)}, state}
  end

  # The files that may not hold the text the compiler read. Mix takes the size
  # of a source before it compiles it and the digest after, and gives a source
  # it compiles again for another the time it started: a source written in
  # that second counts by both. Any other file written in it is late.
  defp late(sources, config, root) do
    own =
      for {path, %{started: started, stamp: stamp}} <- sources,
          do: {path, stamp, if(stamp, do: started, else: started - 1)}

    read =
      for {_path, source} <- sources,
          {path, stamp} <- source.external,
          not is_map_key(sources, path),
          do: {path, stamp, source.started - 1}

    for {path, stamp, last} <- own ++ read ++ config,
        late?(Path.join(root, path), stamp, last),
        into: MapSet.new(),
        do: path
  end

  defp late?(path, stamp, last) do
    case File.stat(path, time: :posix) do
      {:ok, %{mtime: mtime}} when mtime > last -> true
      {:ok, %{size: size}} -> stamp not in [nil, {size, digest(path)}]
      {:error, _} -> stamp not in [nil, {-1, nil}]
    end
  end

  # As `Mix.Compilers.Elixir` takes it.
  defp digest(path) do
    case File.read(path) do
      {:ok, bytes} -> :crypto.hash(:blake2b, bytes)
      {:error, _} -> nil
    end
  end

  defp put(record, dir, state) do
    {held, state} = held_hash(record.deps, state)
    name = [head(record.file, state), hash(record.deps), held, hash(record)]
    path = Path.join(dir, Enum.join(name, "-"))
    Gatehouse.AtomicFile.write!(path, :erlang.term_to_binary(record, [:compressed]))
    state
  end

  defp state(root, dir, records) do
    names =
      case :prim_file.list_dir(dir) do
        {:ok, names} ->
          names |> Enum.map(&to_string/1) |> Enum.group_by(&(&1 |> String.split("-") |> hd()))

        {:error, _} ->
          %{}
      end

    common = {@format, System.version(), System.otp_release(), content(root, "mix.lock")}

    %{
      root: root,
      dir: dir,
      common: hash(common),
      names: names,
      fresh: records,
      records: %{},
      stored: %{},
      contents: %{}
    }
  end

  # The records of `path` that hold: their names, and the public functions they give.
  defp find(path, %{records: records} = state) when is_map_key(records, path),
    do: {records[path], state}

  defp find(path, state) do
    names = Map.get(state.names, head(path, state), [])
    # A file whose imports lead back to it reads no record.
    state = put_in(state.records[path], nil)

    {holding, state} =
      names
      |> Enum.group_by(&(&1 |> String.split("-") |> Enum.at(1)))
      |> Enum.flat_map_reduce(state, fn {deps, [name | _] = names}, state ->
        {held, state} = held_hash(load(name, state).deps, state)
        {Enum.filter(names, &match?([_, ^deps, ^held, _], String.split(&1, "-"))), state}
      end)

    outlines =
      List.wrap(state.fresh[path] && outline(state.fresh[path])) ++
        Enum.map(holding, &load(&1, state))

    public = outlines |> Enum.flat_map(& &1.public) |> Enum.uniq() |> Enum.sort()
    found = if outlines != [], do: %{names: holding, public: public, digest: hash(public)}

    {found, put_in(state.records[path], found)}
  end

  # What finding a record needs of it: its links are the most of it.
  defp outline(record) do
    public =
      for %{name: module, functions: functions} <- record.modules,
          {kind, name, arity} <- functions,
          kind in [:def, :defmacro],
          do: {module, kind, name, arity}

    %{deps: record.deps, public: public}
  end

  defp joined([record]), do: record

  defp joined([%{file: file} | _] = records) do
    modules =
      for {name, same} <- records |> Enum.flat_map(& &1.modules) |> Enum.group_by(& &1.name) do
        [functions, behaviours, finders] =
          for field <- [:functions, :behaviours, :finders], do: union(same, field)

        %{name: name, functions: functions, behaviours: behaviours, finders: finders}
      end

    %__MODULE__{
      file: file,
      deps: union(records, :deps),
      modules: modules,
      links: union(records, :links)
    }
  end

  defp union(maps, field),
    do: maps |> Enum.flat_map(&Map.fetch!(&1, field)) |> Enum.uniq() |> Enum.sort()

  defp load(name, %{stored: stored}) when is_map_key(stored, name), do: stored[name]

  defp load(name, state), do: outline(stored(Path.join(state.dir, name)))

  defp stored(path), do: path |> RawFile.read!() |> :erlang.binary_to_term()

  defp held_hash(deps, state) do
    {hashes, state} = Enum.map_reduce(deps, state, &dep_hash/2)
    {hash(hashes), state}
  end

  defp dep_hash({path, :content}, state) do
    case state.contents do
      %{^path => hash} ->
        {hash, state}

      _ ->
        hash = content(state.root, path)
        {hash, put_in(state.contents[path], hash)}
    end
  end

  defp dep_hash({path, :functions}, state) do
    {found, state} = find(path, state)
    {if(found, do: found.digest, else: hash(nil)), state}
  end

  defp head(path, state) do
    content =
      Map.get_lazy(state.contents, path, fn -> content(state.root, path) end)

    hash({state.common, path, content})
  end

  defp content(root, path) do
    case RawFile.read(Path.join(root, path)) do
      {:ok, bytes} -> hash(bytes)
      {:error, _} -> nil
    end
  end

  defp hash(term) do
    :sha256
    |> :crypto.hash(:erlang.term_to_binary(term))
    |> binary_part(0, 16)
    |> Base.encode16(case: :lower)
  end

  defp rel(path, root), do: Path.relative_to(path, root, force: true)
end
