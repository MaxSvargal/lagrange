# Promoted from openspec/changes/extract-the-design-libraries/contract/design_libraries_test.exs.
# A scenario test stops running the day its change is archived.

Ops.TestSupport.MeasuredTree.warm(:layer_violations, Path.expand("../../../..", __DIR__),
  from: ~w(packages/lagrange_site/ packages/lagrange_browser/ packages/lagrange_canvas/)
)

defmodule Axonn.Promoted.ExtractTheDesignLibraries.DesignLibrariesTest do
  @moduledoc """
  `platform/FR-039/S1` -- a library names no Axonn module.
  `platform/FR-039/S2` -- a library depends on nothing that needs a database.
  `platform/FR-039/S3` -- the layer declaration holds each library.
  """
  use ExUnit.Case, async: true

  @moduletag closure: :tree

  @libraries ~w(lagrange_site lagrange_browser lagrange_canvas)

  @forbidden ~w(ash ash_postgres ecto ecto_sql postgrex oban phoenix phoenix_live_view)

  defp repo_root, do: Path.expand("../../../..", __DIR__)

  defp package(name), do: Path.join([repo_root(), "packages", name])

  defp from_libraries, do: Enum.map(@libraries, &"packages/#{&1}/")

  defp lib_files(name), do: Path.wildcard(Path.join(package(name), "lib/**/*.{ex,heex}"))

  for name <- @libraries do
    @tag scenario: "platform/FR-039/S1"
    @tag subject: "platform/FR-039/S1/name-exists-and-names-no-axonn-module"
    test "#{name} exists and names no Axonn. module" do
      files = lib_files(unquote(name))
      assert files != [], "packages/#{unquote(name)} has no lib files"

      named =
        for path <- files,
            [module] <- Regex.scan(~r/\bAxonn(?:\.[A-Z]\w*)+/, File.read!(path)),
            uniq: true,
            do: "#{Path.relative_to(path, repo_root())}: #{module}"

      assert named == [], Enum.join(named, "\n")
    end

    @tag scenario: "platform/FR-039/S2"
    @tag subject: "platform/FR-039/S2/name-depends-on-no-database-library-and"
    test "#{name} depends on no database library and no umbrella app" do
      mix = Path.join(package(unquote(name)), "mix.exs")
      assert File.exists?(mix), "packages/#{unquote(name)}/mix.exs does not exist"
      source = File.read!(mix)

      deps = for [_, dep] <- Regex.scan(~r/\{:(\w+),/, source), do: dep

      assert deps -- @forbidden == deps,
             "forbidden deps: #{inspect(deps -- (deps -- @forbidden))}"

      refute source =~ "in_umbrella"

      paths = for [_, path] <- Regex.scan(~r/path:\s*"([^"]+)"/, source), do: path

      assert Enum.all?(
               paths,
               &(String.starts_with?(&1, "../lagrange_") or &1 == "../../packages/gatehouse")
             ),
             inspect(paths)

      assert File.exists?(Path.join(package(unquote(name)), "test/test_helper.exs"))
    end
  end

  @tag scenario: "platform/FR-039/S3"
  @tag subject: "platform/FR-039/S3/ops-layers-exs-declares-each-library-and"
  test "ops/layers.exs declares each library, and no library file is a violation" do
    declaration = Ops.Layers.declaration(repo_root())
    library = Keyword.fetch!(declaration[:layers], :library)

    for name <- @libraries do
      assert Enum.any?(library, &String.starts_with?(&1, "packages/#{name}")),
             "packages/#{name} is not declared library"
    end

    from_libraries =
      for {_kind, file, _module} = violation <-
            Ops.TestSupport.MeasuredTree.layer_violations(repo_root(), from: from_libraries()),
          Enum.any?(@libraries, &String.starts_with?(file, "packages/#{&1}/")),
          do: violation

    assert from_libraries == []
  end
end
