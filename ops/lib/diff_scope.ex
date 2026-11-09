defmodule Ops.DiffScope do
  @moduledoc """
  Which content-read or argv-narrowed `precommit` steps a change can affect,
  and on what; a step that only matches paths declares `paths:` in
  `Ops.Gates` instead.

  `precommit` runs these steps on the diff and `prepush --since REF` on the
  paths changed since REF; `prepush` runs each of them whole, so the
  nightly proof of main still reads the whole tree (`deployment/FR-295`).

  | step              | runs when a changed path ...                         | on        |
  |-------------------|------------------------------------------------------|-----------|
  | `format`          | is a formatter input that still exists               | those files |
  | `package_tests`   | is under a package's `test/` or its `test.ceiling`; a changed check module runs it whole | those packages |
  | `gate_answers`    | is a `*_test.exs` under `packages/*/test`; a changed pipeline source (an `.ex` that declares `gates do`, or is gone) or the check's module runs it whole | those files |
  | `test_put_env`    | is a `*_test.exs` under `packages/*/test`, or an `.ex` under `packages/*/test/support`; a changed check module runs it whole | those files |
  | `ash_codegen`     | is under a migration-owning project's `lib/`, `priv/resource_snapshots/` or `priv/repo/migrations/`; a changed `config/` runs it whole | those projects |
  | `shellcheck`      | is a `.sh` that still exists, or is the script | those files |
  | `boundary.packages` | is a package's `lib/` or `test/` file or `mix.exs`; the exemption file or the coverage check runs it whole | those packages |
  | `doc_links`       | is a doc `docs: [links:]` (else `Ops.DocLinks`) globs; any changed path that is gone runs it whole | those docs |

  Changed paths come from `Gatehouse.Gates.changed/0`: what differs from
  where HEAD left the base, committed or not (`verification/FR-1172`).
  """

  @behaviour Gatehouse.Planner

  import Gatehouse.Planner, only: [captures: 2, existing: 2, narrow: 2, run_on: 1]

  @steps ~w(format shellcheck package_tests gate_answers test_put_env ash_codegen boundary.packages doc_links)

  @format_inputs [
    ~r{\Amix\.exs\z},
    ~r{\A\.gatehouse\.exs\z},
    ~r{\Aconfig/[^/]+\.exs\z},
    ~r{\Aops/[^/]+\.exs\z},
    ~r{\Aops/(?:lib|test)/.+\.(?:ex|exs)\z},
    ~r{\Apackages/[^/]+/(?:mix|\.formatter)\.exs\z},
    ~r{\Apackages/[^/]+/(?:config|dev|lib|test)/.+\.(?:ex|exs)\z}
  ]

  @package_test ~r{\A(packages/[^/]+)/(?:test/|test\.ceiling\z)}
  @package_tests_tool ~r{\Aops/(?:lib/package_tests\.ex|lib/framework_vocabulary\.ex|baselines/framework_vocabulary\.tsv)\z}

  @boundary_package ~r{\A(packages/[^/]+)/(?:lib/|test/|mix\.exs\z)}
  @boundary_whole ~r{\A(?:ops/baselines/boundary_exemptions\.tsv|packages/gatehouse/lib/gatehouse/boundary_coverage\.ex)\z}

  @codegen_source ~r{\A(packages/(?:lagrange_kernel|lagrange_billing|lagrange_storage|lagrange_model_access|lagrange_engine|lagrange_observability))/(?:lib/|priv/resource_snapshots/|priv/repo/migrations/)}

  @gate_answer_test ~r{\Apackages/[^/]+/test/.+_test\.exs\z}
  @test_support ~r{\Apackages/[^/]+/test/support/.+\.ex\z}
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

  def plan("format", paths, read) do
    paths
    |> Enum.filter(fn path -> Enum.any?(@format_inputs, &Regex.match?(&1, path)) end)
    |> existing(read)
    |> run_on()
  end

  def plan("shellcheck", paths, read) do
    narrow(
      "ops/scripts/shellcheck.sh" in paths,
      paths |> Enum.filter(&String.ends_with?(&1, ".sh")) |> existing(read)
    )
  end

  def plan("ash_codegen", paths, _read) do
    narrow(
      Enum.any?(paths, &String.starts_with?(&1, "config/")),
      captures(paths, @codegen_source)
    )
  end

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

  def plan("test_put_env", paths, _read) do
    narrow(
      "ops/lib/test_put_env.ex" in paths,
      Enum.filter(
        paths,
        &(Regex.match?(@gate_answer_test, &1) or Regex.match?(@test_support, &1))
      )
    )
  end

  # A deleted or renamed target breaks links in docs nobody touched, so a
  # path that is gone runs every doc (`verification/FR-1083`).
  def plan("doc_links", paths, read) do
    regex = Gatehouse.Glob.to_regex(doc_globs())

    narrow(
      Enum.any?(paths, &match?({:error, _gone}, read.(&1))),
      Enum.filter(paths, &Regex.match?(regex, &1))
    )
  end

  defp doc_globs,
    do: Gatehouse.DocLinks.globs(Gatehouse.Config.root(), Ops.DocLinks.globs())

  defp gate_source?(path, read) do
    Regex.match?(@gate_source, path) and
      case read.(path) do
        {:ok, text} -> String.contains?(text, "gates do")
        {:error, _gone} -> true
      end
  end
end
