defmodule LagrangeAdminKit.Platform.PackageDocsTest do
  @moduledoc """
  `platform/FR-060/S3`: each package's docs filter reads, from the compiled
  docs chunk, the same tier the layers check reads from the module's source.
  """
  use ExUnit.Case, async: true

  @root Path.expand("../../../..", __DIR__)

  defp docs_config(package) do
    {:defmodule, _, [_, [do: body]]} =
      @root
      |> Path.join("packages/#{package}/mix.exs")
      |> File.read!()
      |> Code.string_to_quoted!()

    {_, found} =
      Macro.prewalk(body, %{}, fn
        {:filter_modules, fun} = node, acc -> {node, Map.put(acc, :filter, fun)}
        {:Extension, fun} = node, acc -> {node, Map.put(acc, :extension, fun)}
        node, acc -> {node, acc}
      end)

    Map.new(found, fn {key, quoted} -> {key, quoted |> Code.eval_quoted() |> elem(0)} end)
  end

  defp tier(module) do
    source = module.module_info(:compile)[:source]

    if source,
      do: source |> List.to_string() |> Gatehouse.Graph.References.tiers() |> Map.get(module)
  end

  defp packages do
    for mix <- Path.wildcard(Path.join(@root, "packages/*/mix.exs")),
        package = mix |> Path.dirname() |> Path.basename(),
        app = String.to_atom(package),
        Application.load(app) in [:ok, {:error, {:already_loaded, app}}],
        do: {package, app}
  end

  @tag scenario: "platform/FR-060/S3"
  test "ExDoc lists exactly the public and extension modules, and groups the extension ones" do
    loaded = packages()
    assert {"lagrange_engine", :lagrange_engine} in loaded
    assert {"lagrange_resource", :lagrange_resource} in loaded

    for {package, app} <- loaded,
        config = docs_config(package),
        module <- Application.spec(app, :modules),
        {:docs_v1, _, _, _, doc, meta, _} <- [Code.fetch_docs(module)],
        doc != :hidden,
        tier = tier(module),
        tier != nil do
      assert config.filter.(module, meta) == tier in [:public, :extension],
             "#{package}: #{inspect(module)} is #{tier}, docs filter disagrees"

      assert config.extension.(meta) == (tier == :extension),
             "#{package}: #{inspect(module)} is #{tier}, Extension group disagrees"
    end
  end
end
