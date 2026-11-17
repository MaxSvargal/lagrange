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

    assert Enum.sort(strays) ==
             [{"called.ex", 2}, {"piped.ex", 2}, {"raw.ex", 2}, {"scoped.ex", 2}]
  end

  defp write_lib(dir, name, body) do
    path = Path.join([dir, "packages/gatehouse/lib", name])
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "defmodule W do\n#{body}\nend\n")
  end

  defp walks(dir) do
    SourceRules.load()

    for %{file: "packages/gatehouse/lib/" <> name} = finding <-
          SourceRules.findings(dir, "no_root_walk"),
        do: {name, finding.line, finding.message}
  end

  @tag scenario: "verification/FR-903/S2"
  test "a deep or data-driven wildcard is named with its fix", %{tmp_dir: dir} do
    write_lib(dir, "deep.ex", """
    def a(root), do: Path.wildcard(Path.join(root, "_build/*/lib/*/priv/**/*"))
    def b(root, ref), do: root |> Path.join(ref) |> Path.wildcard()
    """)

    found = walks(dir)
    assert Enum.sort(for {"deep.ex", line, _} <- found, do: line) == [2, 3]

    for {"deep.ex", _, message} <- found do
      assert message =~ "Gatehouse.SourceRules.listed/3"
      assert message =~ "no_root_walk seam"
    end
  end

  @tag scenario: "verification/FR-903/S3"
  test "a bounded literal and a flat listing pass", %{tmp_dir: dir} do
    write_lib(dir, "flat.ex", """
    def a(root), do: Path.wildcard(Path.join(root, "packages/*/mix.exs"))
    def b(dir), do: File.ls!(dir)
    """)

    assert for({"flat.ex", _, _} = found <- walks(dir), do: found) == []
  end

  @tag scenario: "verification/FR-903/S4"
  test "a recursive listing is named", %{tmp_dir: dir} do
    write_lib(dir, "rec.ex", """
    defp walk(dir) do
      for entry <- File.ls!(dir), do: walk(Path.join(dir, entry))
    end

    def fold(dir), do: :filelib.fold_files(dir, ".*", true, fn f, acc -> [f | acc] end, [])
    """)

    assert Enum.sort(for {"rec.ex", line, _} <- walks(dir), do: line) == [2, 6]
  end

  # A repository whose `main` holds the baseline row and whose lane holds
  # two files with walks, two in `w.ex` and one in `other.ex`.
  defp lane(dir) do
    git = fn args -> {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true) end
    git.(~w(init -q -b main))
    git.(~w(config user.name t))
    git.(~w(config user.email t@t))
    File.mkdir_p!(Path.join(dir, "ops/baselines"))

    File.write!(
      Path.join(dir, "ops/baselines/root_walks.tsv"),
      "packages/gatehouse/lib/w.ex\t2\n"
    )

    git.(~w(add -A))
    git.(~w(commit -qm base))
    git.(~w(checkout -q -b lane))

    write_lib(dir, "w.ex", """
    def a(root), do: Path.wildcard(Path.join(root, "**/*.ex"))
    def b(root), do: Path.wildcard(Path.join(root, "**/*.exs"))
    """)

    write_lib(dir, "other.ex", ~S|def c(root), do: Path.wildcard(Path.join(root, "**/*.md"))|)
    git.(~w(add -A))
    git.(~w(commit -qm lane))
  end

  defp baseline(dir, rows),
    do: File.write!(Path.join(dir, "ops/baselines/root_walks.tsv"), rows)

  @tag scenario: "verification/FR-903/S5"
  test "the baseline holds today's walks and only shrinks", %{tmp_dir: dir} do
    lane(dir)
    other = "packages/gatehouse/lib/other.ex\t1\n"
    own = fn n -> "packages/gatehouse/lib/w.ex\t#{n}\n" end
    for_w = fn found -> for {"w.ex", line, message} <- found, do: {line, message} end

    baseline(dir, own.(2) <> other)
    found = walks(dir)
    assert for_w.(found) == []

    assert [{"other.ex", nil, "new baseline row" <> _}] =
             for({"other.ex", _, _} = f <- found, do: f)

    baseline(dir, own.(2))
    assert for({"other.ex", _, _} = f <- walks(dir), do: f) |> length() == 1

    baseline(dir, own.(1))
    assert [{2, "walks over its baseline row of 1" <> _}, {3, _}] = Enum.sort(for_w.(walks(dir)))

    baseline(dir, own.(3))
    assert [{nil, "baseline row 3 is above its 2 walks" <> _}] = for_w.(walks(dir))
  end
end
