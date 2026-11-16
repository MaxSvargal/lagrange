# protects: gates/FR-006 - precommit scans the changed projects with Sobelow,
# defers past the cap with a warning, and a whole run scans every project.
defmodule Gatehouse.SobelowScopeTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Gates, Result, Sobelow, Steps}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @flagged "{:ok, binary} -> :erlang.binary_to_term(binary)"
  @source """
  defmodule App do
    def read(binary) do
      case {:ok, binary} do
        #{@flagged}
      end
    end
  end
  """

  defp fixture(root, names) do
    File.write!(Path.join(root, ".gatehouse.exs"), ~s([sobelow: [projects: "apps/*"]]))

    for name <- names do
      dir = Path.join(root, "apps/#{name}")
      File.mkdir_p!(Path.join(dir, "lib"))
      File.write!(Path.join(dir, "mix.exs"), "")
      File.write!(Path.join(dir, "lib/#{name}.ex"), @source)
      File.write!(Path.join(dir, ".sobelow-skips.tsv"), "check\tfile\tline_text\treason\n")
    end
  end

  # Each project's fixture finding, judged by the real review against its
  # skip table; the scan reports to the test which project it was asked for.
  defp scan(test) do
    fn dir, root, _argv ->
      name = Path.basename(dir)
      send(test, {:scanned, Path.relative_to(dir, root)})

      report = %{
        "findings" => %{
          "high_confidence" => [
            %{
              "type" => "Misc.BinToTerm: Unsafe",
              "file" => "apps/#{name}/lib/#{name}.ex",
              "line" => 4
            }
          ],
          "medium_confidence" => []
        }
      }

      Sobelow.review(dir, JSON.encode!(report), root)
    end
  end

  defp step(root) do
    scan = scan(self())

    %{
      Steps.step(:sobelow)
      | plan: &Sobelow.plan(&1, root),
        run: &Sobelow.run(&1, root, scan)
    }
  end

  defp scanned do
    receive do
      {:scanned, project} -> [project | scanned()]
    after
      0 -> []
    end
  end

  defp gate(root, changed) do
    [result] = Gates.run([step(root)], changed: changed)
    {result, Enum.sort(scanned())}
  end

  @tag subject: "gates/FR-006/S1"
  test "gates/FR-006/S1 one changed project is scanned alone", %{tmp_dir: root} do
    fixture(root, ~w(a b c))

    {result, scanned} = gate(root, ["apps/a/lib/a.ex"])

    assert %Result{status: :failed, message: message} = result
    assert message =~ "apps/a:"
    assert message =~ "Misc.BinToTerm at lib/a.ex:4"
    refute message =~ "apps/b"
    assert scanned == ["apps/a"]
  end

  @tag subject: "gates/FR-006/S2"
  test "gates/FR-006/S2 a diff that touches no scanned file", %{tmp_dir: root} do
    fixture(root, ~w(a b c))

    {result, scanned} = gate(root, ["apps/a/test/a_test.exs", "docs/notes.md"])

    assert result.status == :unaffected
    assert scanned == []
  end

  @tag subject: "gates/FR-006/S3"
  test "gates/FR-006/S3 a skip table edit scans its project", %{tmp_dir: root} do
    fixture(root, ~w(a b c))
    table = Path.join(root, "apps/b/.sobelow-skips.tsv")

    File.write!(
      table,
      "check\tfile\tline_text\treason\nMisc.BinToTerm\tlib/b.ex\t#{@flagged}\tour own cache\n"
    )

    assert {%Result{status: :ok}, ["apps/b"]} = gate(root, ["apps/b/lib/b.ex"])

    File.write!(table, "check\tfile\tline_text\treason\n")
    {result, scanned} = gate(root, ["apps/b/.sobelow-skips.tsv"])

    assert %Result{status: :failed, message: message} = result
    assert message =~ "Misc.BinToTerm at lib/b.ex:4"
    assert scanned == ["apps/b"]
  end

  @tag subject: "gates/FR-006/S4"
  test "gates/FR-006/S4 more changed projects than the cap", %{tmp_dir: root} do
    names = ~w(a b c d e)
    fixture(root, names)

    {result, scanned} = gate(root, Enum.map(names, &"apps/#{&1}/lib/#{&1}.ex"))

    assert %Result{status: :warned, message: message} = result
    for name <- names, do: assert(message =~ "apps/#{name}")
    assert message =~ "mix prepush"
    assert scanned == []
  end

  @tag subject: "gates/FR-006/S4"
  test "gates/FR-006/S4 a cap of 0 defers every changed project", %{tmp_dir: root} do
    fixture(root, ~w(a))

    File.write!(
      Path.join(root, ".gatehouse.exs"),
      ~s([sobelow: [projects: "apps/*", precommit_cap: 0]])
    )

    assert {%Result{status: :warned}, []} = gate(root, ["apps/a/lib/a.ex"])
    assert {%Result{status: :unaffected}, []} = gate(root, ["docs/notes.md"])
  end

  @tag subject: "gates/FR-006/S5"
  test "gates/FR-006/S5 a whole run ignores the diff", %{tmp_dir: root} do
    fixture(root, ~w(a b c))

    {result, scanned} = gate(root, nil)

    assert %Result{status: :failed, message: message} = result
    for name <- ~w(a b c), do: assert(message =~ "apps/#{name}:")
    assert scanned == ["apps/a", "apps/b", "apps/c"]
  end

  test "a project at the root counts every changed path outside its test, deps and _build",
       %{tmp_dir: root} do
    File.write!(Path.join(root, ".gatehouse.exs"), ~s([sobelow: [projects: "."]]))
    File.write!(Path.join(root, "mix.exs"), "")

    assert Sobelow.plan(["lib/app.ex"], root) == {:run, ["--project", "."]}
    assert Sobelow.plan(["test/app_test.exs", "deps/x/mix.exs", "_build/x"], root) == :skip
  end
end
