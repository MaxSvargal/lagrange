defmodule Lagrange.Promoted.ShipTheTestKitsWithTheFramework.KitsTest do
  @moduledoc """
  `testing/FR-036` S1 and S2: the kits compile from packages and their
  beams name no module a product would have to define.
  """
  use ExUnit.Case, async: true

  @package Path.expand("../../..", __DIR__)
  @packages Path.dirname(@package)
  @kits [
    ~w(Lagrange Examples),
    ~w(LagrangeWeb Surface Test),
    ~w(LagrangeWeb Journey),
    ~w(Lagrange Ports Conformance),
    ~w(Lagrange Engine Port Conformance)
  ]
  @concatenated [Unregistered]

  defp kit_of(module) do
    parts = Module.split(module)
    Enum.find(@kits, &(Enum.take(parts, length(&1)) == &1))
  end

  defp kit_beams do
    for beam <- Path.wildcard(Path.join(Mix.Project.build_path(), "lib/*/ebin/Elixir.*.beam")),
        module = beam |> Path.basename(".beam") |> String.to_atom(),
        kit_of(module),
        do: {beam |> Path.dirname() |> Path.dirname() |> Path.basename(), module, beam}
  end

  defp undefined_names(beam) do
    {:ok, {_, [atoms: atoms]}} = :beam_lib.chunks(String.to_charlist(beam), [:atoms])

    for {_index, atom} <- atoms,
        String.starts_with?(Atom.to_string(atom), "Elixir."),
        atom not in @concatenated,
        not Code.ensure_loaded?(atom),
        uniq: true,
        do: atom
  end

  describe "testing/FR-036/S1" do
    @describetag scenario: "testing/FR-036/S1"

    @tag subject: "testing/FR-036/S1"
    test "this package's suite runs the three kits over a fixture product of its own" do
      sources =
        @package |> Path.join("test/**/*_test.exs") |> Path.wildcard() |> Enum.map(&File.read!/1)

      for kit <- ~w(Lagrange.Examples LagrangeWeb.Surface.Test LagrangeWeb.Journey) do
        assert Enum.any?(sources, &(&1 =~ ~r/^\s*use #{Regex.escape(kit)}\b/m)),
               "no test in this package uses #{kit}"
      end

      support =
        @package
        |> Path.join("test/support/**/*.ex")
        |> Path.wildcard()
        |> Enum.map_join("\n", &File.read!/1)

      for {piece, pattern} <- [
            resource: ~r/use Ash\.Resource\b/,
            pipeline: ~r/use Lagrange\.Engine\.Flow\b/,
            live_view: ~r/use Phoenix\.LiveView\b/
          ] do
        assert support =~ pattern, "test/support holds no fixture #{piece}"
      end

      mix_exs = File.read!(Path.join(@package, "mix.exs"))
      refute mix_exs =~ "in_umbrella"
      refute mix_exs =~ ~r{path: "[./]*apps/}
    end

    @tag subject: "testing/FR-036/S1"
    test "the package's compiled modules, its fixture included, name only modules the build defines" do
      named =
        for module <- Application.spec(:lagrange_test_kit_web, :modules),
            undefined <- undefined_names(:code.which(module) |> List.to_string()),
            do: "#{inspect(module)} names #{inspect(undefined)}"

      assert named == [], Enum.join(named, "\n")
    end
  end

  describe "testing/FR-036/S2" do
    @describetag scenario: "testing/FR-036/S2"

    @tag subject: "testing/FR-036/S2"
    test "every kit is compiled from a package and its beams name no module outside the build" do
      beams = kit_beams()

      packages =
        @packages |> Path.join("*/mix.exs") |> Path.wildcard() |> Enum.map(&package_app/1)

      for kit <- @kits do
        assert Enum.any?(beams, fn {_app, module, _beam} -> kit_of(module) == kit end),
               "#{Enum.join(kit, ".")} is not compiled under #{Mix.Project.build_path()}"
      end

      outside =
        for {app, module, _beam} <- beams,
            app not in packages,
            do: "#{inspect(module)} is compiled from #{app}"

      assert outside == [], Enum.join(outside, "\n")

      named =
        for {_app, module, beam} <- beams,
            undefined <- undefined_names(beam),
            do: "#{inspect(module)} names #{inspect(undefined)}"

      assert named == [], Enum.join(named, "\n")
    end
  end

  defp package_app(mix_exs) do
    [_, app] = Regex.run(~r/\bapp: :(\w+)/, File.read!(mix_exs))
    app
  end
end
