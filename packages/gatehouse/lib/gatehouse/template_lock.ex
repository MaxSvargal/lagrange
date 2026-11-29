defmodule Gatehouse.TemplateLock do
  @moduledoc """
  The `:template_lock` step: the product's `mix.lock` and the lock of its
  `deps/lagrange` pin the packages the test template compiles to one version
  each (`testing/FR-078`). A product without `deps/lagrange` passes.
  """
  @moduledoc tier: :internal

  @compared ~w(ash boundary)

  @spec run(Path.t()) :: :ok | {:error, String.t()}
  def run(root) do
    product = Path.join(root, "mix.lock")
    kernel = Path.join(root, "deps/lagrange/mix.lock")

    if File.regular?(product) and File.regular?(kernel) do
      versions = {read(product), read(kernel)}

      case drift(versions) do
        [] -> :ok
        lines -> {:error, Enum.join(lines, "\n")}
      end
    else
      :ok
    end
  end

  defp drift({product, kernel}) do
    for package <- @compared, product[package] != kernel[package] do
      "#{package} is #{product[package] || "absent"} in mix.lock but " <>
        "#{kernel[package] || "absent"} in deps/lagrange/mix.lock: " <>
        "`mix deps.update #{package}`, or move the lagrange pin to the release that locks " <>
        "#{product[package] || "it"}"
    end
  end

  defp read(path) do
    path
    |> Mix.Dep.Lock.read()
    |> Map.new(fn {name, entry} -> {to_string(name), version(entry)} end)
  end

  defp version(entry) when elem(entry, 0) == :hex, do: elem(entry, 2)
  defp version({:git, _url, ref, _opts}), do: ref
  defp version(_entry), do: nil
end
