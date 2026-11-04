defmodule Gatehouse.OpenSpec.Schemas do
  @moduledoc """
  Points a repository's `openspec/schemas` at the workflow schemas this
  package ships, wherever the dependency resolved to: a sibling checkout,
  `LAGRANGE_PATH`, or `deps/`.
  """

  @doc "The schemas directory of the `gatehouse_openspec` the current Mix project resolved."
  def dir do
    package =
      Mix.Project.deps_paths()[:gatehouse_openspec] || Path.dirname(Mix.Project.project_file())

    Path.join(package, "priv/openspec/schemas")
  end

  @doc """
  Makes `root/openspec/schemas` a link to `dir/0`, replacing a link that
  points elsewhere. When the path is a directory, a product's own, each
  shipped schema it does not hold is linked inside it, and nothing in it is
  removed (`verification/FR-1000`).
  """
  @spec link(String.t()) :: :ok | :unchanged | {:error, String.t()}
  def link(root) do
    path = Path.join(root, "openspec/schemas")
    schemas = dir()

    case File.read_link(path) do
      {:ok, target} ->
        if Path.expand(target, Path.dirname(path)) == schemas,
          do: :unchanged,
          else: relink(path, schemas)

      {:error, :enoent} ->
        if File.dir?(Path.join(root, "openspec")),
          do: File.ln_s!(schemas, path),
          else: :unchanged

      {:error, :einval} ->
        if File.dir?(path),
          do: link_beside(path, schemas),
          else: {:error, "#{path} is #{kind(path)}, not a link; remove it to use #{schemas}"}
    end
  end

  defp link_beside(path, schemas) do
    linked =
      for name <- File.ls!(schemas),
          entry = Path.join(path, name),
          not File.exists?(entry) do
        _ = File.rm(entry)
        File.ln_s!(Path.join(schemas, name), entry)
      end

    if linked == [], do: :unchanged, else: :ok
  end

  defp kind(path) do
    case File.lstat(path) do
      {:ok, %File.Stat{type: :directory}} -> "a directory"
      {:ok, %File.Stat{type: :regular}} -> "a file"
      {:ok, %File.Stat{type: type}} -> "a #{type}"
      {:error, reason} -> "unreadable (#{:file.format_error(reason)})"
    end
  end

  defp relink(path, schemas) do
    File.rm!(path)
    File.ln_s!(schemas, path)
  end
end
