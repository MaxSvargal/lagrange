defmodule Lagrange.Platform.Release.Template do
  @moduledoc """
  The files that name a product suite's template database and the command
  that builds it, both in this package (`testing/FR-078`).

  A test helper passes `Lagrange.Platform.Release.template_files/0` as
  `LagrangeTestKit.start/1`'s `:template` and
  the triple from `build/3` to `LagrangeTestKit.Database.mix_build/3` as its
  `:build`. The build runs in this package, under its test repo, so it hands that repo the
  role the running suite connects as (`testing/FR-921`).

  The build compiles into `_build/template`, apart from the package's `_build/test`, where
  another compile, such as a `--force` one, removes beams the build is still loading.
  Template builds hold the kit's role lock, so one writes it at a time.
  """
  @moduledoc tier: :public
  @compile {:no_warn_undefined, Gatehouse.StaleDependents}

  @package Path.expand("../..", __DIR__)
  @package_role "lagrange_kernel_app"
  @support Path.join(@package, "test/support/migrations")
  @kernel_lock Path.expand("../../mix.lock", @package)
  @build Path.join(@package, "_build/template")

  @deprecated "Use Lagrange.Platform.Release.template_files/0 instead. Removed after 2027-03-09."
  @spec files() :: [Path.t()]
  def files, do: Lagrange.Platform.Release.template_files()

  @doc """
  The directory, `mix` arguments and environment that create the roles,
  migrate `migrations` and this package's test-support migrations, whose
  tables its test config declares, and hand ownership to the app role,
  compiling this package against the caller's `deps`. Before it returns, each build in
  `_build/template` compiled against another lock entry below it is marked for a rebuild
  (`Gatehouse.StaleDependents`, where it is loaded). `role` is the app role the
  template holds, or `[owner: o, app: a]`: then the build connects, migrates and owns as
  the owner, and the kit grants the app role its privileges after it (`testing/FR-1182`).
  Raises when two migration files share a version, naming both.
  """
  @spec build([Path.t()], Path.t() | nil, String.t() | keyword()) ::
          {Path.t(), [String.t()], [{String.t(), String.t()}]}
  def build(migrations, deps, role \\ @package_role) do
    migrations = Enum.uniq(Enum.map(migrations, &Path.expand/1) ++ [@support])
    unique_versions!(migrations)
    paths = Enum.flat_map(migrations, &["--migrations-path", &1])

    lock = lock_env(deps)
    mark_stale(lock)

    {@package,
     ~w(do lagrange.db.roles + lagrange.migrate --quiet) ++ paths ++ ~w(+ lagrange.db.own),
     [
       {"MIX_DEPS_PATH", deps},
       {"MIX_BUILD_PATH", @build}
     ] ++ lock ++ connects_as(role)}
  end

  defp mark_stale(lock) do
    lockfile =
      case lock do
        [{"LAGRANGE_TEMPLATE_LOCKFILE", product}] ->
          product

        [] ->
          if File.regular?(@kernel_lock), do: @kernel_lock, else: Path.join(@package, "mix.lock")
      end

    if Code.ensure_loaded?(Gatehouse.StaleDependents) and File.regular?(lockfile),
      do:
        Gatehouse.StaleDependents.mark_lib(Path.join(@build, "lib"), Mix.Dep.Lock.read(lockfile))
  end

  @doc """
  The dependencies both locks name that `product_lock` and `kernel_lock` pin to
  different versions, as `{package, product_version, kernel_version}`.
  """
  @spec lock_drift(Path.t(), Path.t()) :: [{String.t(), String.t() | nil, String.t() | nil}]
  def lock_drift(product_lock, kernel_lock) do
    product = read_lock(product_lock)
    kernel = read_lock(kernel_lock)

    for package <- product |> Map.keys() |> Enum.sort(),
        Map.has_key?(kernel, package),
        product[package] != kernel[package],
        do: {package, product[package], kernel[package]}
  end

  @doc false
  @spec resolve!(Path.t(), Path.t(), Path.t() | nil) :: :ok
  def resolve!(_product_lock, _kernel_lock, nil), do: :ok

  def resolve!(product_lock, kernel_lock, deps) do
    kernel = read_lock(kernel_lock)

    missing =
      for {package, _version} <- Enum.sort(read_lock(product_lock)),
          Map.has_key?(kernel, package),
          not File.dir?(Path.join(deps, package)),
          do: package

    if missing == [],
      do: :ok,
      else:
        raise(
          "template lock: #{Enum.join(missing, ", ")} is in the product's mix.lock but not in #{deps}; " <>
            "run `mix deps.get` in the product"
        )
  end

  @doc "The text that names each drifted package, both versions and the fix."
  @spec drift_message([{String.t(), String.t() | nil, String.t() | nil}]) :: String.t()
  def drift_message(drift) do
    Enum.map_join(drift, "\n", fn {package, product, kernel} ->
      "template lock: #{package} is #{product || "absent"} in the product's mix.lock but " <>
        "#{kernel || "absent"} in lagrange's. The template builds against the product's. " <>
        "Align them with `mix deps.update #{package}` in the product, or move the lagrange pin to the " <>
        "release that locks #{product || "it"}."
    end)
  end

  defp lock_env(deps) do
    if Lagrange.Env.get("LAGRANGE_TEMPLATE_LOCK") == "deps" do
      []
    else
      product = Path.expand(Mix.Project.config()[:lockfile] || "mix.lock")
      resolve!(product, @kernel_lock, deps)

      case lock_drift(product, @kernel_lock) do
        [] -> :ok
        drift -> IO.puts(:stderr, drift_message(drift))
      end

      [{"LAGRANGE_TEMPLATE_LOCKFILE", product}]
    end
  end

  defp read_lock(path) do
    if File.regular?(path) do
      path
      |> Mix.Dep.Lock.read()
      |> Map.new(fn {name, entry} -> {to_string(name), lock_version(entry)} end)
    else
      %{}
    end
  end

  defp lock_version({:hex, _name, version, _, _, _, _, _}), do: version
  defp lock_version({:hex, _name, version, _, _, _, _}), do: version
  defp lock_version({:git, _url, ref, _}), do: ref
  defp lock_version(_), do: nil

  defp connects_as(roles) when is_list(roles),
    do: connects_as(name(Keyword.fetch!(roles, :owner)))

  defp connects_as(role), do: [{"LAGRANGE_TEST_DB_USER", role}]

  defp name(role) when is_list(role), do: Keyword.fetch!(role, :username)
  defp name(role), do: role

  defp unique_versions!(dirs) do
    files = Enum.flat_map(dirs, &Path.wildcard(Path.join(&1, "*.exs")))

    for {version, [_, _ | _] = held} <- Enum.group_by(files, &version/1), version != nil do
      raise ArgumentError,
            "migration version #{version} is held by more than one file: " <>
              Enum.join(held, " and ") <> ". Give one of them a new version."
    end
  end

  defp version(file) do
    case Regex.run(~r/^(\d+)_[_a-z0-9]+\.exs$/, Path.basename(file)) do
      [_, version] -> version
      nil -> nil
    end
  end
end
