defmodule Ops.Starter do
  @moduledoc """
  The starter product of `lagrange_platform.install` (`platform/FR-065`),
  generated into `tmp/starter` against `packages/*`: it compiles with
  warnings as errors, its tests pass, and it names no module tiered
  internal.
  """

  alias Gatehouse.Graph.References
  alias Gatehouse.PackageSurface

  @env [
    {"MIX_ENV", "test"},
    {"MIX_BUILD_PATH", nil},
    {"MIX_DEPS_PATH", nil},
    {"MIX_TEST_PARTITION", nil},
    {"DATABASE_URL", nil},
    {"AXONN_DB_HOST", nil},
    {"AXONN_DB_PORT", nil},
    {"AXONN_TEST_DB_HOST", nil},
    {"AXONN_TEST_DB_PORT", nil},
    {"AXONN_TEST_DB_NAME", nil},
    {"LAGRANGE_TEST_DB_HOST", nil},
    {"LAGRANGE_TEST_DB_PORT", nil},
    {"LAGRANGE_TEST_DB_NAME", nil}
  ]

  @packages ~w(lagrange_kernel lagrange_billing lagrange_storage lagrange_engine lagrange_model_access lagrange_resource lagrange_test_kit)

  @doc "Generates the starter into `dir` and raises naming whatever fails."
  @spec check(Path.t(), Path.t()) :: :ok
  def check(root, dir \\ "tmp/starter") do
    dir = Path.expand(dir, root)
    files = generate(root, dir)

    public_only!(files, tiers(root))

    for args <- [~w(compile --warnings-as-errors), ~w(test)] do
      case System.cmd("mix", args, cd: dir, env: @env, stderr_to_stdout: true) do
        {_, 0} ->
          Mix.shell().info("starter product: mix #{Enum.join(args, " ")} passed")

        {output, _} ->
          Mix.raise("starter product: mix #{Enum.join(args, " ")} failed\n" <> output)
      end
    end

    :ok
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

    unless File.exists?(Path.join(dir, "deps")),
      do: File.ln_s!(Path.join(root, "deps"), Path.join(dir, "deps"))

    File.cp!(Path.join(root, "mix.lock"), Path.join(dir, "mix.lock"))
    seed_build(root, dir)
    files
  end

  defp seed_build(root, dir) do
    target = Path.join(dir, "_build/test/lib")
    File.mkdir_p!(target)

    for lib <- File.ls!(Path.join(root, "_build/test/lib")),
        File.dir?(Path.join(root, "deps/" <> lib)),
        not File.exists?(Path.join(target, lib)) do
      File.cp_r!(Path.join(root, "_build/test/lib/" <> lib), Path.join(target, lib),
        dereference_symlinks: true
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

  @doc "Each `{file, module}` where a generated Elixir file names a module `tiers` holds as internal."
  @spec internal_references(%{String.t() => String.t()}, %{module() => atom()}) ::
          [{String.t(), module()}]
  def internal_references(files, tiers) do
    for {path, source} <- Enum.sort(files),
        Path.extname(path) in [".ex", ".exs"],
        module <- named(source),
        tiers[module] == :internal,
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
