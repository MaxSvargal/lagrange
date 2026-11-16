defmodule Ops.Gates.NoRootWalkTest do
  @moduledoc "`verification/FR-903`: gate and rule code walks no tree from a root."
  use ExUnit.Case, async: true

  alias Ops.Gates.SourceRules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @bodies %{
    "called.ex" => ~S|def a(root), do: Path.wildcard(Path.join(root, "**/*.ex"))|,
    "piped.ex" => ~S{def b(root), do: root |> Path.join("**/*.exs") |> Path.wildcard()},
    "scoped.ex" => ~S{def c(root), do: root |> Path.join("lib/**/*.ex") |> Path.wildcard()},
    # guards: a walk through Gatehouse.RawFile follows symlinks as Path.wildcard does
    "raw.ex" => ~S{def d(root), do: root |> Path.join("**") |> Gatehouse.RawFile.wildcard()}
  }

  @tag scenario: "verification/FR-903/S1"
  test "a root-wide wildcard in rule code is named, in either spelling", %{tmp_dir: dir} do
    SourceRules.load()

    for {name, body} <- @bodies do
      path = Path.join([dir, "packages/gatehouse/lib", name])
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, "defmodule W do\n  #{body}\nend\n")
    end

    strays =
      for %{file: "packages/gatehouse/lib/" <> name, line: line} <-
            SourceRules.findings(dir, "no_root_walk"),
          line != nil,
          do: {name, line}

    assert Enum.sort(strays) == [{"called.ex", 2}, {"piped.ex", 2}, {"raw.ex", 2}]
  end
end
