defmodule Gatehouse.Tests.RuleTests do
  @moduledoc """
  Reports test files that enforce a declaration rule from outside, against
  the `rule_tests:` baseline of `tests:`, in both directions; it never blocks
  (`testing/FR-085`). A file counts when it reads DSL introspection (`Info`)
  or scans syntax, and enumerates the tree's modules or files. A verifier's
  fixture test enumerates nothing, so it does not count.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.Tests.Settings

  @reads ~r/\b(Spark\.Dsl\.Extension\.get_|[A-Z][A-Za-z0-9.]*\.Info\.[a-z_]+[?!]?\(|Code\.string_to_quoted|Macro\.(pre|post)walk)/
  @enumerates ~r/Application\.spec\(|:application\.get_key|Ash\.Domain\.Info\.resources\(|Ash\.Info\.domains\(|Path\.wildcard\(|:code\.all_loaded|Mix\.Project\.|ash_domains/

  @impl true
  def blocking?, do: false

  @impl true
  def findings(root) do
    case Gatehouse.Config.section(:tests, root)[:rule_tests] do
      nil ->
        []

      file ->
        baseline = baseline(Path.join(root, file))
        census = census(root)

        new =
          for path <- census -- baseline,
              do:
                finding(
                  path,
                  "enforces a declaration rule from outside; move the rule into its DSL's verifier (testing/FR-084), or add a row to #{file}"
                )

        stale =
          for path <- baseline -- census,
              do: finding(file, "#{path} no longer enforces a rule from outside; remove its row")

        new ++ stale
    end
  end

  defp finding(file, message), do: %Finding{rule: "rule_tests", file: file, message: message}

  @doc "The test files under `root` that enforce a declaration rule from outside, sorted."
  @spec census(Path.t()) :: [String.t()]
  def census(root) do
    settings = Settings.get(root)

    for path <- tracked(root),
        Settings.test?(settings, path),
        source = File.read!(Path.join(root, path)),
        Regex.match?(@reads, source) and Regex.match?(@enumerates, source),
        do: path
  end

  defp tracked(root) do
    case System.cmd("git", ~w(ls-files --cached --others --exclude-standard -- *_test.exs),
           cd: root,
           stderr_to_stdout: true
         ) do
      {out, 0} ->
        out
        |> String.split("\n", trim: true)
        |> Enum.filter(&File.regular?(Path.join(root, &1)))
        |> Enum.sort()

      _ ->
        []
    end
  end

  defp baseline(path) do
    case File.read(path) do
      {:ok, text} ->
        for line <- String.split(text, "\n"),
            line = String.trim(line),
            line != "" and not String.starts_with?(line, "#"),
            do: line |> String.split("\t") |> hd()

      {:error, _} ->
        []
    end
  end
end
