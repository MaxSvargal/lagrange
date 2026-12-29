defmodule Gatehouse.CodeLinks.Tracer do
  @moduledoc """
  The compiler tracer behind `Gatehouse.CodeLinks` (`testing/FR-12202`): it
  counts the compiler's events per file and keeps each finished module's
  definitions. It needs only Elixir, so `elixir -r` loads it into the compile
  of any package. An event it cannot keep names the file and drops that
  file's record; the compile goes on.
  """

  @table __MODULE__

  @doc "Traces, from now on, every file under `root` but its fetched dependencies."
  def start(root) do
    parent = self()

    spawn(fn ->
      :ets.new(@table, [:named_table, :public, write_concurrency: true])
      send(parent, @table)
      Process.sleep(:infinity)
    end)

    receive do
      @table -> :ok
    end

    :persistent_term.put(@table, {Path.expand(root) <> "/", System.os_time(:second)})
    Code.put_compiler_option(:tracers, [__MODULE__ | Code.get_compiler_option(:tracers)])
  end

  def trace(event, env) do
    {root, _started} = :persistent_term.get(@table)

    if String.starts_with?(env.file, root) and not String.starts_with?(env.file, root <> "deps/"),
      do: keep(event, env)

    :ok
  rescue
    error -> failed(env.file, Exception.message(error))
  catch
    _kind, reason -> failed(env.file, inspect(reason))
  end

  # `mix test` turns the definitions off for the test files it loads.
  defp keep(:start, env) do
    if String.ends_with?(env.file, ".exs"), do: Code.put_compiler_option(:debug_info, true)
  end

  defp keep({kind, meta, module, name, arity}, env)
       when kind in [:remote_function, :remote_macro, :imported_function, :imported_macro],
       do: count(env, kind, {module, {name, arity}}, meta)

  defp keep({kind, meta, name, arity}, env) when kind in [:local_function, :local_macro],
    do: count(env, kind, {env.module, {name, arity}}, meta)

  defp keep({:alias_reference, meta, module}, env), do: count(env, :alias, module, meta)
  defp keep({:struct_expansion, meta, module, _keys}, env), do: count(env, :struct, module, meta)
  defp keep({:import, meta, module, _opts}, env), do: count(env, :import, module, meta)
  defp keep({:compile_env, _app, _path, _value}, env), do: count(env, :compile_env, nil, [])

  defp keep({:on_module, bytecode, _none}, env) do
    {:ok, {_module, [{~c"Dbgi", definitions}]}} = :beam_lib.chunks(bytecode, [~c"Dbgi"])
    :ets.insert(@table, {{:module, env.file, env.module}, definitions})
  end

  defp keep(_event, _env), do: :ok

  defp count(env, kind, to, meta) do
    from = {env.module, env.function || :body}
    key = {env.file, from, kind, to, meta[:line] || env.line}
    :ets.update_counter(@table, key, 1, {key, 0})
  end

  defp failed(file, message) do
    if :ets.insert_new(@table, {{:failed, file}, message}), do: report(file, message)
    :ok
  rescue
    ArgumentError -> report(file, message)
  end

  defp report(file, message),
    do: IO.puts(:stderr, "code links: #{file} has no record: #{message}")

  @doc "What was traced, with the Mix project it was compiled for."
  def facts do
    {root, started} = :persistent_term.get(@table)
    rows = :ets.tab2list(@table)

    %{
      root: String.trim_trailing(root, "/"),
      started: started,
      events: for({{_, _, _, _, _} = event, count} <- rows, do: {event, count}),
      modules: for({{:module, file, module}, defs} <- rows, do: {file, module, defs}),
      failed: for({{:failed, file}, _message} <- rows, do: file),
      loaded: Code.required_files(),
      project: project()
    }
  end

  defp project do
    fetched = Mix.Project.deps_path() <> "/"
    own = {Mix.Project.config()[:app], File.cwd!()}

    %{
      build: Mix.Project.build_path(),
      apps: [own | Enum.reject(Mix.Project.deps_paths(), &fetched?(&1, fetched))],
      file: Mix.Project.project_file(),
      config: Enum.filter(Mix.Project.config_files(), &(Path.extname(&1) == ".exs"))
    }
  end

  defp fetched?({_app, path}, fetched), do: String.starts_with?(path, fetched)

  @doc "Writes `facts/0` to `path`, or says why it could not."
  def dump(path) do
    File.write!(path, :erlang.term_to_binary(facts()))
  rescue
    error -> IO.puts(:stderr, "code links: no records: #{Exception.message(error)}")
  end
end

if out = System.get_env("GATEHOUSE_CODE_LINKS") do
  Gatehouse.CodeLinks.Tracer.start(System.fetch_env!("GATEHOUSE_CODE_LINKS_ROOT"))
  System.at_exit(fn _status -> Gatehouse.CodeLinks.Tracer.dump(out) end)
end
