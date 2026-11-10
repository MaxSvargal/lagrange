defmodule Ops.DiffScope do
  @moduledoc """
  Which content-read or argv-narrowed `precommit` steps a change can affect,
  and on what; a step that only matches paths declares `paths:` in
  `Ops.Gates` instead. The rows below are this repository's own; every other
  scoped step is `Gatehouse.Planner.Diff`'s.

  `precommit` runs these steps on the diff and `prepush --since REF` on the
  paths changed since REF; `prepush` runs each of them whole, so the
  nightly proof of main still reads the whole tree (`deployment/FR-295`).

  | step              | runs when a changed path ...                         | on        |
  |-------------------|------------------------------------------------------|-----------|
  | `package_tests`   | is under a package's `test/` or its `test.ceiling`; a changed check module runs it whole | those packages |
  | `gate_answers`    | is a `*_test.exs` under `packages/*/test`; a changed pipeline source (an `.ex` that declares `gates do`, or is gone) or the check's module runs it whole | those files |
  | `boundary.packages` | is a package's `lib/` or `test/` file or `mix.exs`; the exemption file or the coverage check runs it whole | those packages |

  Changed paths come from `Gatehouse.Gates.changed/0`: what differs from
  where HEAD left the base, committed or not (`verification/FR-1172`).
  """

  @behaviour Gatehouse.Planner

  import Gatehouse.Planner, only: [captures: 2, narrow: 2]

  @steps ~w(format shellcheck package_tests gate_answers test_put_env ash_codegen boundary.packages doc_links)

  @package_test ~r{\A(packages/[^/]+)/(?:test/|test\.ceiling\z)}
  @package_tests_tool ~r{\Aops/(?:lib/package_tests\.ex|lib/framework_vocabulary\.ex|baselines/framework_vocabulary\.tsv)\z}

  @boundary_package ~r{\A(packages/[^/]+)/(?:lib/|test/|mix\.exs\z)}
  @boundary_whole ~r{\A(?:ops/baselines/boundary_exemptions\.tsv|packages/gatehouse/lib/gatehouse/boundary_coverage\.ex)\z}

  @gate_answer_test ~r{\Apackages/[^/]+/test/.+_test\.exs\z}
  @gate_source ~r{\Apackages/[^/]+/(?:lib|dev|test/support)/.+\.ex\z}

  @doc "The step names this module scopes."
  def steps, do: @steps

  @doc """
  `:skip` when no changed path can affect `step`, else `{:run, argv}`: the
  extra arguments that narrow it (`[]` runs it on its usual scope).

  `read` returns a path's text, `{:ok, text}` or `{:error, _}` for a file
  that is gone; it defaults to reading from the repository root.
  """
  @spec plan(String.t(), [String.t()], (String.t() -> {:ok, String.t()} | {:error, term()})) ::
          :skip | {:run, [String.t()]}
  def plan(step, paths, read \\ Gatehouse.Planner.reader())

  def plan("package_tests", paths, _read) do
    narrow(
      Enum.any?(paths, &Regex.match?(@package_tests_tool, &1)),
      captures(paths, @package_test)
    )
  end

  def plan("gate_answers", paths, read) do
    narrow(
      Enum.any?(
        paths,
        &(&1 == "packages/lagrange_engine/lib/lagrange/engine/gate_answers.ex" or
            gate_source?(&1, read))
      ),
      Enum.filter(paths, &Regex.match?(@gate_answer_test, &1))
    )
  end

  def plan("boundary.packages", paths, _read) do
    narrow(
      Enum.any?(paths, &Regex.match?(@boundary_whole, &1)),
      captures(paths, @boundary_package)
    )
  end

  def plan(step, paths, read), do: Gatehouse.Planner.Diff.plan(step, paths, read)

  defp gate_source?(path, read) do
    Regex.match?(@gate_source, path) and
      case read.(path) do
        {:ok, text} -> String.contains?(text, "gates do")
        {:error, _gone} -> true
      end
  end
end
