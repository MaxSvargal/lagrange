if Code.ensure_loaded?(Gatehouse.Check) do
  defmodule LagrangeGen.TestHygiene.Check do
    @moduledoc """
    `LagrangeGen.TestHygiene` as a `Gatehouse.Check` over a generated app's test
    tree: it advises and never fails its step (`verification/FR-066`,
    `testing/FR-054`).
    """
    @moduledoc tier: :public
    @behaviour Gatehouse.Check

    alias LagrangeGen.TestHygiene

    @impl Gatehouse.Check
    def blocking?, do: false

    @impl Gatehouse.Check
    def findings(root), do: findings(root, Map.new(files(root), &{&1, :all}))

    @doc "The findings on the lines of `added`, `%{path => MapSet | :all}` relative to `root`."
    def findings(root, added) do
      for finding <- TestHygiene.findings_in(root, added) do
        struct(Gatehouse.Finding,
          rule: to_string(finding.rule),
          file: finding.file,
          line: finding.line,
          message: "use #{finding.instead} #{finding.hint}"
        )
      end
    end

    defp files(root) do
      root
      |> Path.join("test/**/*.{ex,exs}")
      |> Path.wildcard()
      |> Enum.map(&Path.relative_to(&1, root))
    end
  end
end
