defmodule LagrangeGen.PackageSplitTest do
  @moduledoc "`platform/FR-014` S2 and S3: what `lagrange_app` and `lagrange_gen` depend on and name."
  use ExUnit.Case, async: false

  @packages Path.expand("../../..", __DIR__)

  defp deps("lagrange_gen"), do: Enum.map(Mix.Project.config()[:deps], &elem(&1, 0))

  defp deps(package) do
    {:ok, ast} = Code.string_to_quoted(File.read!(Path.join(@packages, "#{package}/mix.exs")))

    {_, [list]} =
      Macro.prewalk(ast, [], fn
        {:defp, _, [{:deps, _, _}, [do: list]]} = node, acc -> {node, [list | acc]}
        node, acc -> {node, acc}
      end)

    for dep <- list do
      case dep do
        {name, _} when is_atom(name) -> name
        {:{}, _, [name | _]} when is_atom(name) -> name
        call -> flunk("#{package}/mix.exs lists a dependency through #{Macro.to_string(call)}")
      end
    end
  end

  defp sources(package), do: Path.wildcard(Path.join(@packages, "#{package}/lib/**/*.{ex,exs}"))

  defp named_modules(app) do
    for module <- Application.spec(app, :modules),
        {:ok, {_, [atoms: atoms]}} = :beam_lib.chunks(:code.which(module), [:atoms]),
        {_index, atom} <- atoms,
        uniq: true,
        do: Atom.to_string(atom)
  end

  describe "platform/FR-014/S2" do
    @describetag scenario: "platform/FR-014/S2"

    @tag subject: "platform/FR-014/S2"
    test "lagrange_app lists no igniter and no source of it names Igniter" do
      refute :igniter in deps("lagrange_app")

      naming =
        for file <- sources("lagrange_app"),
            File.read!(file) =~ ~r/\bIgniter\b/,
            do: Path.relative_to(file, @packages)

      assert naming == []
    end
  end

  describe "platform/FR-014/S3" do
    @describetag scenario: "platform/FR-014/S3"

    @tag subject: "platform/FR-014/S3"
    test "neither package depends on or names Axonn, and the runtime does not need the generator" do
      for package <- ~w(lagrange_app lagrange_gen) do
        axonn = Enum.filter(deps(package), &String.starts_with?(Atom.to_string(&1), "axonn"))
        assert axonn == [], "#{package} depends on #{inspect(axonn)}"
      end

      refute :lagrange_gen in deps("lagrange_app")

      for app <- [:lagrange_app, :lagrange_gen] do
        named = Enum.filter(named_modules(app), &String.starts_with?(&1, "Elixir.Axonn"))
        assert named == [], "#{app} names #{Enum.join(named, ", ")}"
      end
    end

    @tag subject: "platform/FR-014/S3"
    test "no package defines AxonnKit" do
      defining =
        for dir <- ["lib", "test/support"],
            file <- Path.wildcard(Path.join(@packages, "*/#{dir}/**/*.{ex,exs}")),
            File.read!(file) =~ ~r/^\s*defmodule\s+AxonnKit\b/m,
            do: Path.relative_to(file, @packages)

      assert defining == []
    end
  end
end
