defmodule Gatehouse.DeadPathsTest do
  use ExUnit.Case, async: true

  alias Gatehouse.DeadPaths

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp project(root, config, files \\ []) do
    File.write!(Path.join(root, ".gatehouse.exs"), inspect(config, limit: :infinity))

    for file <- files do
      path = Path.join(root, file)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, "")
    end
  end

  @tag subject: "testing/FR-924/S3"
  test "a baseline file that does not exist and a glob that matches nothing are named",
       %{tmp_dir: root} do
    project(root,
      memory: [baseline: "ops/baselines/memory.tsv"],
      bookkeeping: [kinds: [surface: ["**/studio-surface.ceiling"]]]
    )

    messages = root |> DeadPaths.findings() |> Enum.map(& &1.message)

    assert Enum.any?(messages, &(&1 =~ "memory.baseline names `ops/baselines/memory.tsv`"))
    assert Enum.any?(messages, &(&1 =~ "bookkeeping.kinds names `**/studio-surface.ceiling`"))
  end

  @tag subject: "testing/FR-924/S3"
  test "the kinds an installer writes wait for a project to grow into them", %{tmp_dir: root} do
    project(root, bookkeeping: [kinds: Gatehouse.Bookkeeping.default_kinds()])

    assert DeadPaths.findings(root) == []
  end

  test "an entry that matches is no finding", %{tmp_dir: root} do
    project(
      root,
      [
        memory: [baseline: "ops/memory.tsv"],
        bookkeeping: [
          kinds: [keyed: ["**/test.ceiling"]],
          hints: %{"ops/memory.tsv" => "mix write"}
        ],
        boundary: [apps: "packages/*"],
        docs: [paths: ["docs/*.md"]]
      ],
      ~w(ops/memory.tsv packages/a/test.ceiling docs/a.md)
    )

    assert DeadPaths.findings(root) == []
  end

  # `verification/FR-1081`: a `docs: [links:]` glob that matches no file leaves
  # `doc_links` reading nothing.
  test "a doc_links glob that matches nothing is named", %{tmp_dir: root} do
    project(root, [docs: [links: ["docs/agents/**/*.md", "gone/**/*.md"]]], ~w(docs/agents/a.md))

    assert [%{message: "docs.links names `gone/**/*.md`" <> _}] = DeadPaths.findings(root)
  end

  defmodule Stepped do
    def steps(_gate) do
      [
        %Gatehouse.Step{
          name: "stale",
          run: fn _argv -> :ok end,
          fix: nil,
          paths: ["ops/baselines/gone.tsv"]
        }
      ]
    end
  end

  test "braces across directories match as the step's glob does", %{tmp_dir: root} do
    File.mkdir_p!(Path.join(root, "lib/b"))
    File.write!(Path.join(root, "lib/b/c.ex"), "")

    File.write!(Path.join(root, ".gatehouse.exs"), """
    [shell: [scripts: ["lib/{a,b/c}.ex"]]]
    """)

    assert DeadPaths.findings(root) == []

    File.write!(Path.join(root, ".gatehouse.exs"), """
    [shell: [scripts: ["lib/{a,d/e}.ex"]]]
    """)

    assert [%{message: "shell.scripts names `lib/{a,d/e}.ex`" <> _}] = DeadPaths.findings(root)
  end

  @tag scenario: "testing/FR-930/S1"
  test "a memory row naming no gate step fails, naming the row", %{tmp_dir: root} do
    project(root, [memory: [baseline: "memory.tsv"], gates: Stepped], ~w(ops/baselines/gone.tsv))
    File.write!(Path.join(root, "memory.tsv"), "stale\t10\ngone\t20\nunit:case\t5\n")

    assert [%{rule: "stale_row", file: "memory.tsv", line: 2, message: message}] =
             DeadPaths.findings(root)

    assert message =~ "`gone` names no gate step"
  end

  test "a gate step's paths count" do
    assert {"step stale", "ops/baselines/gone.tsv"} in DeadPaths.entries(gates: Stepped)
  end

  test "an extension adds its section's keys" do
    defmodule Extension do
      def key, do: :extended
      def paths, do: [[:baseline]]
    end

    assert DeadPaths.entries(extensions: [Extension], extended: [baseline: "ops/x.tsv"]) ==
             [{"extended.baseline", "ops/x.tsv"}]
  end
end
