if Code.ensure_loaded?(Gatehouse.Check) do
  defmodule Mix.Tasks.LagrangeGen.CheckTests do
    use Boundary, classify_to: LagrangeGen
    @example "mix lagrange_gen.check_tests"
    @moduledoc """
    Prints the `LagrangeGen.TestHygiene.Check` findings on the test lines changed since
    the last commit, each with the test-kit entry to use instead
    (`testing/FR-054`). Outside a git repository every test line counts. It
    advises and always exits 0.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Prints the test lines that bypass the test kit, with what to use instead"

    use Mix.Task

    alias LagrangeGen.TestHygiene
    alias LagrangeGen.TestHygiene.Check

    @impl Mix.Task
    def run(_argv) do
      findings = Check.findings(".", added())

      for finding <- findings do
        Mix.shell().info("#{finding.file}:#{finding.line}: #{finding.rule}, #{finding.message}")
      end

      if findings == [], do: Mix.shell().info("No test line bypasses the test kit.")
    end

    defp added do
      with {diff, 0} <- git(["diff", "--unified=0", "--no-color", "HEAD", "--", "test/"]),
           {untracked, 0} <- git(["ls-files", "--others", "--exclude-standard", "--", "test/"]) do
        untracked
        |> String.split("\n", trim: true)
        |> Map.new(&{&1, :all})
        |> Map.merge(TestHygiene.added_lines(diff))
      else
        _not_a_repository -> Map.new(Path.wildcard("test/**/*.{ex,exs}"), &{&1, :all})
      end
    end

    defp git(args), do: System.cmd("git", args, stderr_to_stdout: true)
  end
end
