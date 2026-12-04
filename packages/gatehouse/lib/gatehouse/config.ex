defmodule Gatehouse.Config do
  @moduledoc """
  Reads `.gatehouse.exs`, a keyword list at the project root evaluated the
  way `.credo.exs` is. An unknown key fails with the known ones listed. A
  module under `extensions:` implements `Gatehouse.Config.Section`, adds its
  key and validates its own section. While an extension is not loaded in
  this project, unknown keys pass unvalidated: the project that loads it
  validates them.
  """
  @moduledoc tier: :public

  require Logger

  @file_name ".gatehouse.exs"
  @keys [
    :base,
    :readonly,
    :gates,
    :planner,
    :table,
    :docs,
    :tests,
    :bookkeeping,
    :append_only,
    :boundary,
    :compile_connected,
    :memory,
    :step_inputs,
    :skill_budget,
    :kit,
    :skills,
    :complexity,
    :registries,
    :package_surface,
    :graph,
    :mutation,
    :shell,
    :source_rules,
    :prompt_names,
    :rule_checks,
    :doctests,
    :dsl_examples,
    :dsl_rules,
    :text,
    :ash_codegen,
    :sobelow,
    :heavy_run,
    :heavy,
    :budget,
    :vm_schedulers,
    :brief,
    :codemap,
    :maintain,
    :deps_audit,
    :repo,
    :events,
    :sessions,
    :prices,
    :prices_as_of,
    :lanes,
    :review,
    :preflight,
    :handback,
    :persons,
    :ceilings,
    :land,
    :extensions
  ]

  @doc """
  The project root: the `:root` override, else the nearest directory at or
  above the working directory holding `.gatehouse.exs`, else the working
  directory.
  """
  def root, do: override(:root) || find(File.cwd!())

  # The seams a test sets, all in the one `:gatehouse, :overrides` keyword:
  # `:root`, `:base` (the ref `Gatehouse.Base.with_ref/2` scopes),
  # `:base_mirror` (the mirror a prepush run judges against, scoped by `Gatehouse.Gates`),
  # `:base_env` (the `GATEHOUSE_BASE` reading, a value or `:unset`),
  # `:step_run_id` (a prepush step-log run id), `:cache_dir`, `:file_reader` (a function in place of `File.read/1` for `Gatehouse.SourceCache.read/1`), `:docker_free_bytes`, `:disk_free_bytes`, `:disk_floor_env`
  # (a value or `:unset`), `:cheap_env` (the `GATEHOUSE_CHEAP_*` readings, a map), `:heavy_port`, `:heavy_runs`, `:loadavg` (a load file or a number for `Gatehouse.HeavyRun.Seat.load/0`), `:env` (the OS variables `env/1` reads, a map), `:host_seats` (the host seat ports), `:docker`, `:git` and `:shellcheck`
  # (executables), `:ps_command` (`{executable, args}` that lists the machine's processes), and `:mix_test` (a function in place of
  # `Gatehouse.Mutation.Runner.mix_test/5` for `Gatehouse.Tests.ReachReplay`), and `:land_proof`
  # (the seats, start and pause of the lander's remote proof, `Gatehouse.OpenSpec.Land.Steps`) and
  # `:land_now` (the lander's clock, a function returning a `DateTime`), and `:ready_cmd` (the
  # command runner of `Gatehouse.OpenSpec.WorktreeReady` in `mix gatehouse.worktree.ready` and the lander).
  #
  # A seam is node-wide (`put_override/2`) or scoped (`put_scoped/2`). A
  # scoped value lives in the setting process and reaches the processes that
  # name it in `$callers` or `$ancestors`, and the ones it lends it to with
  # `lend/1`; it ends with that process. A scoped value wins over the
  # node-wide one.
  @scoped {__MODULE__, :scoped}
  @lent __MODULE__.Lent

  @doc false
  @spec override(atom()) :: term()
  def override(key) do
    case scoped(key) do
      {:ok, value} -> value
      :error -> Keyword.get(overrides(), key)
    end
  end

  @doc false
  @spec put_scoped(atom(), term()) :: :ok
  def put_scoped(key, value) do
    Process.put(@scoped, Map.put(Process.get(@scoped, %{}), key, value))
    unless :persistent_term.get(@scoped, false), do: :persistent_term.put(@scoped, true)
    :ok
  end

  @doc """
  Runs `fun` with `key` scoped to `value` in the calling process, the
  process's own earlier scoped value back after it. Only the caller and the
  processes that name it see the value, so two runs side by side on one node
  each read their own.
  """
  @spec with_scoped(atom(), term(), (-> result)) :: result when result: term()
  def with_scoped(key, value, fun) do
    previous = Map.fetch(Process.get(@scoped, %{}), key)
    put_scoped(key, value)

    try do
      fun.()
    after
      scoped = Process.get(@scoped, %{})

      case previous do
        {:ok, value} -> Process.put(@scoped, Map.put(scoped, key, value))
        :error -> Process.put(@scoped, Map.delete(scoped, key))
      end
    end
  end

  @doc false
  @spec lend(pid()) :: :ok
  def lend(pid) when is_pid(pid), do: ask(holder(), {:lend, pid, self()})

  @doc false
  @spec lent_rows(pid()) :: [{pid(), pid()}]
  def lent_rows(owner) do
    case Process.whereis(@lent) do
      nil -> []
      holder -> ask(holder, {:rows, owner})
    end
  end

  defp scoped(key) do
    if :persistent_term.get(@scoped, false) do
      Enum.find_value(chain(), :error, &scoped_in(&1, key))
    else
      :error
    end
  end

  defp chain do
    own = [self() | Process.get(:"$callers", [])] ++ ancestors()
    own ++ Enum.flat_map(own, &lenders/1)
  end

  defp ancestors do
    Process.get(:"$ancestors", [])
    |> Enum.map(fn
      pid when is_pid(pid) -> pid
      name -> Process.whereis(name)
    end)
    |> Enum.filter(&is_pid/1)
  end

  defp lenders(pid) do
    if :ets.whereis(@lent) == :undefined,
      do: [],
      else: for({_, owner} <- :ets.lookup(@lent, pid), do: owner)
  end

  defp scoped_in(pid, key) when pid == self(),
    do: fetch(Process.get(@scoped), key)

  defp scoped_in(pid, key) do
    case Process.info(pid, {:dictionary, @scoped}) do
      {_, map} -> fetch(map, key)
      _ended -> nil
    end
  end

  defp fetch(map, key) when is_map(map) do
    case Map.fetch(map, key) do
      {:ok, value} -> {:ok, value}
      :error -> nil
    end
  end

  defp fetch(_none, _key), do: nil

  # One unlinked holder per node owns the lent table and drops an owner's
  # rows when the owner ends. Whoever registers first is the holder.
  defp holder do
    case Process.whereis(@lent) do
      nil ->
        caller = self()
        ref = make_ref()

        spawn(fn ->
          registered =
            try do
              Process.register(self(), @lent)
            rescue
              ArgumentError -> false
            end

          send(caller, ref)

          if registered do
            :ets.new(@lent, [:named_table, :public, :bag, read_concurrency: true])
            hold()
          end
        end)

        receive do: (^ref -> holder())

      pid ->
        pid
    end
  end

  defp hold do
    receive do
      {from, ref, {:lend, pid, owner}} ->
        Process.monitor(owner)
        :ets.insert(@lent, {pid, owner})
        send(from, {ref, :ok})

      {from, ref, {:rows, owner}} ->
        send(from, {ref, :ets.match_object(@lent, {:_, owner})})

      {:DOWN, _, :process, owner, _} ->
        :ets.match_delete(@lent, {:_, owner})
    end

    hold()
  end

  defp ask(holder, message) do
    ref = Process.monitor(holder)

    send(holder, {self(), ref, message})

    receive do
      {^ref, reply} ->
        Process.demonitor(ref, [:flush])
        reply

      {:DOWN, ^ref, :process, _, reason} ->
        exit({:gatehouse_lent_holder_down, reason})
    end
  end

  @doc """
  The OS variable `name`, read through the `:env` override first: a map of
  names to values, where a nil value reads as unset.
  """
  @spec env(String.t()) :: String.t() | nil
  def env(name) do
    case Map.fetch(override(:env) || %{}, name) do
      {:ok, value} -> value
      :error -> System.get_env(name)
    end
  end

  @doc "The `:env` override as a child process's `env:` list, nil unsetting."
  @spec child_env() :: [{String.t(), String.t() | nil}]
  def child_env, do: Map.to_list(override(:env) || %{})

  @doc false
  @spec put_override(atom(), term()) :: :ok
  def put_override(key, value), do: update(&Keyword.put(&1, key, value))

  @doc false
  @spec delete_override(atom()) :: :ok
  def delete_override(key), do: update(&Keyword.delete(&1, key))

  @doc false
  @spec with_override(atom(), term(), (-> result)) :: result when result: term()
  def with_override(key, value, fun) do
    previous = Keyword.fetch(overrides(), key)
    put_override(key, value)

    try do
      fun.()
    after
      case previous do
        {:ok, value} -> put_override(key, value)
        :error -> delete_override(key)
      end
    end
  end

  defp overrides, do: Application.get_env(:gatehouse, :overrides, [])

  # One keyword in one env key, so a change is read-modify-write: take a
  # lock, or two tests setting different seams could lose one.
  defp update(fun) do
    :global.trans({{__MODULE__, :overrides}, self()}, fn ->
      Application.put_env(:gatehouse, :overrides, fun.(overrides()))
    end)
  end

  defp find(dir) do
    cond do
      File.regular?(Path.join(dir, @file_name)) -> dir
      Path.dirname(dir) == dir -> File.cwd!()
      true -> find(Path.dirname(dir))
    end
  end

  @doc "The Ash domains `app` names in its env."
  def ash_domains(app) do
    _ = Application.load(app)
    Application.get_env(app, :ash_domains, [])
  end

  @doc "The path of `.gatehouse.exs` under `root`."
  def path(root \\ root()), do: Path.join(root, @file_name)

  @doc "The validated config under `root`; `[]` when the file is absent."
  def read(root \\ root()) do
    file = path(root)

    if File.regular?(file) do
      {config, _} = Code.eval_file(file)
      validate(config)
    else
      []
    end
  end

  @doc "`config` validated against the known keys and each extension's section."
  def validate(config) when is_list(config) do
    {extensions, unloaded} =
      Enum.split_with(Keyword.get(config, :extensions, []), &Code.ensure_loaded?/1)

    keys = @keys ++ Enum.map(extensions, & &1.key())

    config = if unloaded == [], do: Keyword.validate!(config, keys), else: config

    Enum.reduce(extensions, config, fn module, acc ->
      key = module.key()
      if Keyword.has_key?(acc, key), do: Keyword.update!(acc, key, &module.validate/1), else: acc
    end)
  end

  def validate(other),
    do: raise(ArgumentError, "#{@file_name} must return a keyword list, got: #{inspect(other)}")

  @doc """
  The value of `key` under `root`, else `default`. Only `key`'s own section
  is validated; a top-level key this code does not know (a newer
  `.gatehouse.exs` read by a running VM) is left out with a warning, where
  `read/1` fails on it.
  """
  def get(key, default \\ nil, root \\ root()), do: Keyword.get(read_key(root, key), key, default)

  defp read_key(root, key) do
    file = path(root)

    if File.regular?(file) do
      {config, _} = Code.eval_file(file)
      if not is_list(config), do: validate(config)

      {extensions, unloaded} =
        Enum.split_with(Keyword.get(config, :extensions, []), &Code.ensure_loaded?/1)

      known = @keys ++ Enum.map(extensions, & &1.key())
      unknown = if unloaded == [], do: Enum.uniq(Keyword.keys(config) -- known), else: []

      if unknown != [],
        do: Logger.warning("#{file}: unknown keys #{inspect(unknown)} left out of this read")

      config = Keyword.drop(config, unknown)

      module = Enum.find(extensions, &(&1.key() == key))

      if module && Keyword.has_key?(config, key),
        do: Keyword.update!(config, key, &module.validate/1),
        else: config
    else
      []
    end
  end

  @doc "The section `key` under `root` as a keyword list, `[]` when absent."
  def section(key, root \\ root()), do: get(key, [], root)
end
