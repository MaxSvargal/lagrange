defmodule Gatehouse.RunMemoTest do
  @moduledoc """
  `testing/FR-1293`: the steps of one gate run share one memo of the files
  they read, so each file is read from disk at most once per run, each step
  reports what it reports alone, and a second run reads again.

  A counting `:file_reader` seam stands in for `File.read/1`; the four steps
  start after nothing, so the gate runs each in its own process.
  """
  # protects: testing/FR-1293, a gate run whose steps each read every file again, or a memo that outlives its run
  use ExUnit.Case, async: true

  alias Gatehouse.{Config, Finding, Gates, GitFixture, Step}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # "Hello" in Russian, as escapes so this file holds no Cyrillic.
  @word "\u{041F}\u{0440}\u{0438}\u{0432}\u{0435}\u{0442}"

  defmodule Rules do
    @behaviour Gatehouse.SourceRules
    import Gatehouse.SourceRules

    def rules,
      do: [forbids("no_sleep", "**/lib/**/*.ex", text("Process.sleep("), "use a message")]
  end

  setup %{tmp_dir: dir} do
    config = [
      text: [cyrillic: :forbid],
      bookkeeping: [kinds: [surface: ["**/gone.ceiling"]]]
    ]

    GitFixture.repo!(dir, %{
      ".gatehouse.exs" => inspect(config, limit: :infinity),
      "packages/a/lib/a.ex" => "defmodule A do\n  def nap, do: Process.sleep(1)\nend\n",
      "packages/a/README.md" => "# A\n\n#{@word}\n",
      "packages/b/lib/b.ex" => "defmodule B do\n  def hi, do: \"#{@word}\"\nend\n",
      "packages/b/README.md" => "# B\n\nRun `mix gatehouse.nope` first.\n",
      "packages/c/lib/c.ex" => "defmodule C, do: def(ok, do: :ok)\n",
      "packages/c/README.md" => "# C\n\nSee `mix gatehouse.nope` and `mix c.missing`.\n"
    })

    reads = :ets.new(:reads, [:public, :set])

    Config.put_scoped(:file_reader, fn path ->
      :ets.update_counter(reads, path, 1, {path, 0})
      File.read(path)
    end)

    {:ok, reads: reads}
  end

  defp scanners(root) do
    [
      {"source_rules", fn -> Gatehouse.SourceRules.findings([Rules], root) end},
      {"text", fn -> Gatehouse.Text.findings(root) end},
      {"dead_paths", fn -> Gatehouse.DeadPaths.findings(root) end},
      {"prompt_names", fn -> Gatehouse.PromptNames.check(root, paths: ["**/*.md"], tasks: []) end}
    ]
  end

  defp described(found), do: found |> Enum.map(&describe/1) |> Enum.sort()

  defp describe(%Finding{} = finding), do: Finding.describe(finding)
  defp describe(%{file: file, line: line, message: message}), do: "#{file}:#{line}: #{message}"

  defp alone(root), do: Map.new(scanners(root), fn {name, scan} -> {name, described(scan.())} end)

  # One gate run of the four scanners side by side; each step sends what it found.
  defp gate(root) do
    parent = self()

    steps =
      for {name, scan} <- scanners(root) do
        struct!(Step,
          name: name,
          fix: {:edit, "x"},
          after: [],
          run: fn _ ->
            send(parent, {:found, name, described(scan.())})
            :ok
          end
        )
      end

    results = Gates.run(steps)
    assert Enum.map(results, & &1.status) == [:ok, :ok, :ok, :ok]

    Map.new(scanners(root), fn {name, _} ->
      assert_received {:found, ^name, found}
      {name, found}
    end)
  end

  defp counts(reads), do: Map.new(:ets.tab2list(reads))

  @tag scenario: "testing/FR-1293/S1"
  test "testing/FR-1293/S1 four scanners side by side read each file once", %{
    tmp_dir: root,
    reads: reads
  } do
    expected = alone(root)
    assert expected["text"] != [] and expected["prompt_names"] != []
    assert expected["source_rules"] != [] and expected["dead_paths"] != []
    :ets.delete_all_objects(reads)

    assert gate(root) == expected

    counts = counts(reads)
    assert Map.has_key?(counts, Path.join(root, "packages/b/README.md"))
    assert Enum.filter(counts, fn {_path, n} -> n > 1 end) == []
  end

  @tag scenario: "testing/FR-1293/S2"
  test "testing/FR-1293/S2 a second run reads a changed file again", %{
    tmp_dir: root,
    reads: reads
  } do
    gate(root)
    changed = Path.join(root, "packages/c/README.md")
    File.write!(changed, "# C\n\n#{@word} `mix c.other`\n")
    :ets.delete_all_objects(reads)

    found = gate(root)

    assert counts(reads)[changed] == 1
    assert Enum.any?(found["text"], &(&1 =~ "packages/c/README.md:3"))
    assert Enum.any?(found["prompt_names"], &(&1 =~ "c.other"))
    refute Enum.any?(found["prompt_names"], &(&1 =~ "c.missing"))
  end
end
