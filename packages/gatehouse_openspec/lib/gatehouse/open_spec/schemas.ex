defmodule Gatehouse.OpenSpec.Schemas do
  @moduledoc """
  Points a repository's `openspec/schemas` at the workflow schemas this
  package ships, wherever the dependency resolved to: a sibling checkout,
  `LAGRANGE_PATH`, or `deps/`.
  """

  @schemas Path.expand("../../../priv/openspec/schemas", __DIR__)

  @doc "The schemas directory of the resolved `gatehouse_openspec`."
  def dir, do: @schemas

  @doc "Makes `root/openspec/schemas` a link to `dir/0`, replacing a link that points elsewhere."
  @spec link(String.t()) :: :ok | :unchanged | {:error, String.t()}
  def link(root) do
    path = Path.join(root, "openspec/schemas")

    case File.read_link(path) do
      {:ok, target} ->
        if Path.expand(target, Path.dirname(path)) == @schemas,
          do: :unchanged,
          else: relink(path)

      {:error, :enoent} ->
        if File.dir?(Path.join(root, "openspec")),
          do: File.ln_s!(@schemas, path),
          else: :unchanged

      {:error, :einval} ->
        {:error, "#{path} is a directory, not a link; remove it to use #{@schemas}"}
    end
  end

  defp relink(path) do
    File.rm!(path)
    File.ln_s!(@schemas, path)
  end
end
