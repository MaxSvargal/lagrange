if Mix.env() == :test do
  defmodule Lagrange.TestKit.Source do
    @moduledoc """
    A grader reads source by module (`testing/FR-032`): `source_of/1` reads the
    file the module was compiled from, resolved against this checkout.
    """

    use Boundary, top_level?: true, check: [in: false, out: false]
    @moduledoc tier: :internal

    @roots ~w(apps packages ops)

    @doc false
    @spec source_of(module()) :: String.t()
    def source_of(module) do
      {:module, ^module} = Code.ensure_loaded(module)
      module.module_info(:compile)[:source] |> List.to_string() |> local() |> File.read!()
    end

    defp local(path) do
      parts = Path.split(path)

      with index when is_integer(index) <- Enum.find_index(parts, &(&1 in @roots)),
           root when is_binary(root) <- checkout(),
           here = Path.join([root | Enum.drop(parts, index)]),
           true <- File.regular?(here) do
        here
      else
        _ -> path
      end
    end

    defp checkout do
      File.cwd!()
      |> Path.split()
      |> then(&for n <- length(&1)..1//-1, do: Path.join(Enum.take(&1, n)))
      |> Enum.find(&File.dir?(Path.join(&1, "openspec")))
    end
  end
end
