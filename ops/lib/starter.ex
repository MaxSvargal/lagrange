defmodule Ops.Starter do
  @moduledoc """
  The starter product of `lagrange_kernel.install` (`platform/FR-065`),
  generated into `tmp/starter` against `packages/*`: it names no module
  tiered internal, knows the framework checkout only in `mix.exs`
  (`platform/FR-079`), takes storage from its installer, compiles with warnings
  as errors, its tests pass (`summarize` settles), its generated host
  playbook passes Ansible's syntax check, the doctor passes, and its
  release builds and boots against a throwaway PostgreSQL
  (`platform/FR-076`).
  """

  alias Gatehouse.Graph.References
  alias Gatehouse.PackageSurface

  @env [
    {"MIX_ENV", "test"},
    {"MIX_BUILD_PATH", nil},
    {"MIX_DEPS_PATH", nil},
    {"MIX_TEST_PARTITION", nil},
    {"DATABASE_URL", nil},
    {"LAGRANGE_DB_HOST", nil},
    {"LAGRANGE_DB_PORT", nil},
    {"LAGRANGE_TEST_DB_HOST", nil},
    {"LAGRANGE_TEST_DB_PORT", nil},
    {"LAGRANGE_TEST_DB_NAME", nil},
    {"LAGRANGE_TEST_DB_USER", nil}
  ]

  @packages ~w(lagrange_kernel lagrange_billing lagrange_storage lagrange_engine lagrange_model_access lagrange_resource lagrange_test_kit)

  @doc "The packages, under `packages/`, the starter is built from."
  @spec packages() :: [String.t()]
  def packages, do: @packages

  @doc "Generates the starter into `dir` and raises naming whatever fails."
  @spec check(Path.t(), Path.t()) :: :ok
  def check(root, dir \\ "tmp/starter") do
    refuse_unbuilt!(root)
    dir = Path.expand(dir, root)
    files = generate(root, dir)

    public_only!(files, tiers(root))
    knows_no_checkout!(dir)

    for args <- [
          ~w(lagrange_storage.install --yes),
          ~w(gatehouse.connection --ceiling connection.ceiling),
          ~w(compile --warnings-as-errors),
          ~w(test),
          ~w(lagrange.host.playbook),
          ~w(host.converge --dry-run -- --syntax-check)
        ],
        do: mix!(dir, args, @env, "starter product")

    seed_build(root, dir, "dev")
    dev = List.keystore(@env, "MIX_ENV", 0, {"MIX_ENV", "dev"})

    for args <- [~w(lagrange.doctor), ~w(release --overwrite --quiet)],
        do: mix!(dir, args, dev, "starter product")

    boot!(root, dir)
  end

  # A dependency artifact missing from the tree fails the starter minutes in with a NIF load error;
  # the check names it in a second (`testing/FR-1327`).
  defp refuse_unbuilt!(root) do
    case Gatehouse.OpenSpec.Warm.check(root) do
      [] ->
        :ok

      findings ->
        Mix.raise(
          "the starter check: #{root} has a missing dependency artifact\n" <>
            Enum.join(Gatehouse.OpenSpec.Warm.describe(findings), "\n")
        )
    end
  end

  @doc "The test environment a generated product runs `mix` in, scrubbed of the umbrella's paths."
  @spec env() :: [{String.t(), String.t() | nil}]
  def env, do: @env

  @doc "Runs `mix args` in `dir` and raises under `label` with its output when it fails."
  @spec mix!(Path.t(), [String.t()], [{String.t(), String.t() | nil}], String.t()) :: :ok
  def mix!(dir, args, env, label) do
    case System.cmd("mix", args, cd: dir, env: env, stderr_to_stdout: true) do
      {_, 0} -> Mix.shell().info("#{label}: mix #{Enum.join(args, " ")} passed")
      {output, _} -> Mix.raise("#{label}: mix #{Enum.join(args, " ")} failed\n" <> output)
    end
  end

  @boot """
  {:ok, _} = Application.ensure_all_started(:my_product)
  true = is_pid(Process.whereis(MyProduct.Supervisor))
  """

  defp boot!(root, dir) do
    image = postgres_image(root)

    {out, 0} =
      Gatehouse.HeldPort.run(
        fn port ->
          System.cmd(
            "docker",
            [
              "run",
              "-d",
              "--rm",
              "--tmpfs",
              "/var/lib/postgresql",
              "-p",
              "127.0.0.1:#{port}:5432"
            ] ++
              ~w(-e POSTGRES_PASSWORD=postgres -e POSTGRES_DB=my_product_dev) ++ [image],
            stderr_to_stdout: true
          )
        end,
        record: &port_taken(root, &1)
      )

    id = out |> String.split("\n", trim: true) |> List.last() |> String.trim()

    try do
      {_, 0} =
        System.cmd("docker", [
          "exec",
          id,
          "sh",
          "-c",
          "until pg_isready -qh 127.0.0.1; do sleep 0.2; done"
        ])

      {port, 0} = System.cmd("docker", ["port", id, "5432/tcp"])
      url = "ecto://postgres:postgres@#{String.trim(port)}/my_product_dev"
      release = Path.join(dir, "_build/dev/rel/my_product/bin/my_product")
      env = List.keystore(@env, "DATABASE_URL", 0, {"DATABASE_URL", url})

      for {stage, code} <- [
            {"migrate", "{:ok, _} = Lagrange.Platform.Release.migrate()"},
            {"boot", @boot}
          ] do
        case System.cmd(release, ["eval", code], env: env, stderr_to_stdout: true) do
          {_, 0} -> Mix.shell().info("starter product: release #{stage} passed")
          {output, _} -> Mix.raise("starter product: release #{stage} failed\n" <> output)
        end
      end

      :ok
    after
      System.cmd("docker", ["rm", "-f", "-v", id], stderr_to_stdout: true)
    end
  end

  defp port_taken(root, row) do
    Mix.shell().info(
      "starter product: port #{row["port"]} was taken (port_bind), try #{row["attempt"]}: #{row["line"]}"
    )

    Gatehouse.EnvClass.record(root, Map.merge(row, %{"step" => "starter", "slice" => "boot"}))
  end

  defp postgres_image(root) do
    case Regex.run(
           ~r/^LAGRANGE_POSTGRES_IMAGE=(\S+)/m,
           File.read!(Path.join(root, "services.env"))
         ) do
      [_, image] -> image
      nil -> Mix.raise("starter product: services.env names no POSTGRES_IMAGE")
    end
  end

  @doc "Writes the starter's files into `dir`, with the umbrella's deps, lock and built deps."
  @spec generate(Path.t(), Path.t()) :: %{String.t() => String.t()}
  def generate(root, dir) do
    packages = Path.relative_to(Path.join(root, "packages"), dir, force: true)
    files = apply(Lagrange.Platform.Starter, :files, ["my_product", [packages: packages]])

    for {path, contents} <- files do
      target = Path.join(dir, path)
      File.mkdir_p!(Path.dirname(target))
      if File.read(target) != {:ok, contents}, do: File.write!(target, contents)
    end

    share_deps(root, dir)
    files
  end

  @doc "Gives the product at `dir` the umbrella's deps, lock and built test deps."
  @spec share_deps(Path.t(), Path.t()) :: :ok
  def share_deps(root, dir) do
    unless File.exists?(Path.join(dir, "deps")),
      do: File.ln_s!(Path.join(root, "deps"), Path.join(dir, "deps"))

    File.cp!(Path.join(root, "mix.lock"), Path.join(dir, "mix.lock"))
    seed_build(root, dir, "test")
    :ok
  end

  @build_marks ~w(.mix/compile.elixir_scm .mix/gatehouse.deps_lock)

  @doc """
  Copies into `dir` each dependency build of `root`'s `_build/<env>` that `dir`
  lacks or holds at another manifest or stamp, then marks `dir`'s stale
  dependents, so the starter rebuilds no dependency the umbrella has built.
  """
  @spec seed_build(Path.t(), Path.t(), String.t()) :: [Path.t()]
  def seed_build(root, dir, env) do
    source = Path.join(root, "_build/#{env}/lib")
    target = Path.join(dir, "_build/#{env}/lib")
    File.mkdir_p!(target)

    for lib <- if(File.dir?(source), do: File.ls!(source), else: []),
        File.dir?(Path.join(root, "deps/" <> lib)),
        not same_build?(Path.join(source, lib), Path.join(target, lib)) do
      File.rm_rf!(Path.join(target, lib))
      File.cp_r!(Path.join(source, lib), Path.join(target, lib), dereference_symlinks: true)
    end

    Gatehouse.StaleDependents.mark(dir)
  end

  defp same_build?(source, target) do
    File.exists?(target) and
      Enum.all?(
        @build_marks,
        &(File.read(Path.join(source, &1)) == File.read(Path.join(target, &1)))
      )
  end

  @doc "Raises naming each place the product at `dir` knows the framework checkout (`platform/FR-079`)."
  @spec knows_no_checkout!(Path.t()) :: :ok
  def knows_no_checkout!(dir) do
    case apply(Lagrange.Product.Wiring, :findings, [dir]) do
      [] ->
        :ok

      found ->
        Mix.raise(
          "starter product knows the framework checkout:\n" <>
            Enum.map_join(found, "\n", fn {path, line, message} ->
              "  #{path}:#{line}: #{message}"
            end)
        )
    end
  end

  @doc "The tier of each module the starter's packages define."
  @spec tiers(Path.t()) :: %{module() => atom()}
  def tiers(root) do
    for package <- @packages,
        path <- PackageSurface.lib_files(Path.join(root, "packages/" <> package)),
        reduce: %{} do
      acc -> Map.merge(acc, References.tiers(path))
    end
  end

  @doc "Raises naming each generated file and the internal module it names."
  @spec public_only!(%{String.t() => String.t()}, %{module() => atom()}) :: :ok
  def public_only!(files, tiers) do
    case internal_references(files, tiers) do
      [] -> :ok
      found -> Mix.raise("starter product names internal modules:\n" <> report(found))
    end
  end

  @doc "Each `{file, module}` where a generated Elixir file names a module `tiers` holds as internal or untagged (`platform/FR-088`)."
  @spec internal_references(%{String.t() => String.t()}, %{module() => atom()}) ::
          [{String.t(), module()}]
  def internal_references(files, tiers) do
    for {path, source} <- Enum.sort(files),
        Path.extname(path) in [".ex", ".exs"],
        module <- named(source),
        tiers[module] in [:internal, :untagged],
        uniq: true,
        do: {path, module}
  end

  defp named(source) do
    ast = Code.string_to_quoted!(source, columns: false)
    aliases = PackageSurface.aliases(ast)

    {_, found} =
      Macro.prewalk(ast, [], fn
        {:alias, _, [{{:., _, [{:__aliases__, _, base}, :{}]}, _, suffixes} | _]} = node, acc ->
          {node, for({:__aliases__, _, parts} <- suffixes, do: base ++ parts) ++ acc}

        {:__aliases__, _, parts} = node, acc ->
          {node, [PackageSurface.resolve(parts, aliases) | acc]}

        node, acc ->
          {node, acc}
      end)

    for parts <- found, Enum.all?(parts, &is_atom/1), do: Module.concat(parts)
  end

  defp report(found),
    do: Enum.map_join(found, "\n", fn {path, module} -> "  #{path}: #{inspect(module)}" end)
end
