if Mix.env() == :test do
  defmodule Lagrange.TestKit.GeneratedApp.DepsCache do
    @moduledoc """
    The run's dependency cache for test-generated apps (`testing/FR-042`):
    one directory per lockfile, named by the SHA-256 of its bytes, holding
    the locked dependencies' sources and a hex home whose registry cache
    lets a generated app's `mix deps.get` resolve with `HEX_OFFLINE=1`.
    """
    @moduledoc tier: :internal

    require Logger

    alias Lagrange.TestKit.GeneratedApp

    @doc "Where the run's caches live: `$LAGRANGE_GENERATED_DEPS`, or a directory under the system tmp."
    @spec root() :: Path.t()
    def root do
      case System.get_env("LAGRANGE_GENERATED_DEPS") do
        dir when dir in [nil, ""] -> Path.join(System.tmp_dir!(), "lagrange-generated-deps")
        dir -> dir
      end
    end

    @doc "The cache key of a lockfile's bytes."
    @spec key(binary()) :: String.t()
    def key(lock), do: :crypto.hash(:sha256, lock) |> Base.encode16(case: :lower)

    @doc """
    The cache for the project at `app_root`, built when no cache holds its
    lockfile. Takes `root:`, `seed: false` (start with no dependency
    sources) and `fetch:` (`(dir, env) -> {output, status}`). Returns
    `{:built, dir}`, `{:reused, dir}` or `{:error, message}`.
    """
    @spec ensure(Path.t(), keyword()) :: {:built | :reused, Path.t()} | {:error, String.t()}
    def ensure(app_root, opts \\ []) do
      lock = File.read!(Path.join(app_root, "mix.lock"))
      key = key(lock)
      dir = Path.join(Keyword.get_lazy(opts, :root, &root/0), key)

      if whole?(dir) do
        {:reused, dir}
      else
        discard(dir)
        build(app_root, key, dir, opts)
      end
    end

    @doc "Whether `dir` holds every dependency it lists with at least one file at its top."
    @spec whole?(Path.t()) :: boolean()
    def whole?(dir) do
      File.dir?(dir) and
        Enum.all?(ls(Path.join(dir, "deps")), fn name ->
          Enum.any?(
            ls(Path.join([dir, "deps", name])),
            &File.regular?(Path.join([dir, "deps", name, &1]))
          )
        end)
    end

    @doc "Moves `dir` aside and removes it, so no reader sees it half deleted."
    @spec discard(Path.t()) :: :ok
    def discard(dir) do
      trash = "#{dir}.stale-#{System.unique_integer([:positive])}"
      if File.rename(dir, trash) == :ok, do: File.rm_rf(trash)
      :ok
    end

    defp build(app_root, key, dir, opts) do
      staging = "#{Path.dirname(dir)}/.#{key}-#{System.unique_integer([:positive])}"
      File.mkdir_p!(staging)

      try do
        for name <- ["mix.exs", "mix.lock", "vendor"],
            from = Path.join(app_root, name),
            File.exists?(from),
            do: GeneratedApp.clone!(from, Path.join(staging, name))

        if Keyword.get(opts, :seed, true), do: seed!(staging)
        hex_home!(Path.join(staging, "hex"))
        fetch = Keyword.get(opts, :fetch, &fetch/2)

        case fetch.(staging, env(staging)) do
          {_output, 0} -> publish(staging, dir)
          {output, status} -> {:error, failed(key, status, output)}
        end
      after
        File.rm_rf(staging)
      end
    end

    defp publish(staging, dir) do
      case File.rename(staging, dir) do
        :ok ->
          {:built, dir}

        {:error, _taken} ->
          if File.dir?(dir), do: {:reused, dir}, else: {:error, "could not publish #{dir}"}
      end
    end

    defp failed(key, status, output) do
      "the dependency cache for lockfile #{key} could not be filled (exit #{status}); " <>
        "run `mix test.generated_deps` with the network up\n\n" <> GeneratedApp.tail(output, 40)
    end

    defp seed!(staging) do
      deps = Path.join(staging, "deps")
      File.mkdir_p!(deps)

      for name <- Map.keys(Mix.Dep.Lock.read(Path.join(staging, "mix.lock"))),
          from = Path.join(Mix.Project.deps_path(), to_string(name)),
          File.dir?(from),
          do: GeneratedApp.clone!(from, Path.join(deps, to_string(name)))
    end

    defp hex_home!(home) do
      File.mkdir_p!(home)
      source = System.get_env("HEX_HOME") || Path.expand("~/.hex")

      for name <- ["cache.ets", "cache.bin"],
          registry = Path.join(source, name),
          File.regular?(registry),
          do: GeneratedApp.clone!(registry, Path.join(home, name))
    end

    defp env(dir) do
      [
        {"MIX_ENV", "test"},
        {"HEX_HOME", Path.join(dir, "hex")},
        {"MIX_DEPS_PATH", Path.join(dir, "deps")}
      ]
    end

    defp fetch(dir, env) do
      case GeneratedApp.shell(dir, [{"HEX_OFFLINE", "1"} | env], "mix deps.get") do
        {_output, 0} = fetched ->
          fetched

        {output, _status} ->
          Logger.warning("the offline fetch missed; fetching from the registry\n" <> output)
          GeneratedApp.shell(dir, env, "mix deps.get")
      end
    end

    @doc """
    Gives `app_root` its own copy of the cache at `dir` and returns the
    environment its `mix` runs under: offline, on that copy.
    """
    @spec clone_into!(Path.t(), Path.t()) :: [{String.t(), String.t()}]
    def clone_into!(dir, app_root) do
      deps = Path.join(app_root, "deps")
      home = Path.join([app_root, "_build", "hex"])
      File.mkdir_p!(deps)
      File.mkdir_p!(Path.dirname(home))

      for name <- ls(Path.join(dir, "deps")),
          to = Path.join(deps, name),
          not File.exists?(to),
          do: GeneratedApp.clone!(Path.join([dir, "deps", name]), to)

      unless File.exists?(home), do: GeneratedApp.clone!(Path.join(dir, "hex"), home)

      [{"HEX_OFFLINE", "1"}, {"HEX_HOME", home}, {"MIX_DEPS_PATH", deps}]
    end

    defp ls(dir) do
      case File.ls(dir) do
        {:ok, names} -> names
        {:error, _none} -> []
      end
    end

    @doc "Fills the run's cache for the lockfile of each project in `roots`, online."
    @spec fill!([Path.t()]) :: [{:built | :reused, Path.t()}]
    def fill!(roots) do
      for app_root <- roots do
        case ensure(app_root) do
          {:error, message} -> raise message
          ready -> ready
        end
      end
    end
  end
end
