defmodule Gatehouse.Config do
  @moduledoc """
  Reads `.gatehouse.exs`, a keyword list at the project root evaluated the
  way `.credo.exs` is. An unknown key fails with the known ones listed. A
  module under `extensions:` implements `Gatehouse.Config.Section`, adds its
  key and validates its own section.
  """
  @moduledoc tier: :public

  @file_name ".gatehouse.exs"
  @keys [
    :base,
    :gates,
    :planner,
    :table,
    :docs,
    :tests,
    :bookkeeping,
    :boundary,
    :compile_connected,
    :memory,
    :skill_budget,
    :complexity,
    :registries,
    :package_surface,
    :graph,
    :mutation,
    :shell,
    :source_rules,
    :ash_codegen,
    :sobelow,
    :brief,
    :codemap,
    :maintain,
    :extensions
  ]

  @doc """
  The project root: the `:gatehouse, :root` application env, else the
  nearest directory at or above the working directory holding
  `.gatehouse.exs`, else the working directory.
  """
  def root, do: Application.get_env(:gatehouse, :root) || find(File.cwd!())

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
    extensions = Keyword.get(config, :extensions, [])

    for module <- extensions, not Code.ensure_loaded?(module) do
      raise ArgumentError, "#{@file_name}: extension #{inspect(module)} is not loaded"
    end

    config = Keyword.validate!(config, @keys ++ Enum.map(extensions, & &1.key()))

    Enum.reduce(extensions, config, fn module, acc ->
      key = module.key()
      if Keyword.has_key?(acc, key), do: Keyword.update!(acc, key, &module.validate/1), else: acc
    end)
  end

  def validate(other),
    do: raise(ArgumentError, "#{@file_name} must return a keyword list, got: #{inspect(other)}")

  @doc "The value of `key` under `root`, else `default`."
  def get(key, default \\ nil, root \\ root()), do: Keyword.get(read(root), key, default)

  @doc "The section `key` under `root` as a keyword list, `[]` when absent."
  def section(key, root \\ root()), do: get(key, [], root)

  @doc "The base ref a diff is taken against: the `base:` setting, else `\"main\"` (`verification/FR-1003`)."
  def base(root \\ root()), do: get(:base, "main", root)
end
