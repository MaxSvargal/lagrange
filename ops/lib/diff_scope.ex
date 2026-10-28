defmodule Ops.DiffScope do
  @moduledoc """
  Which content-read or argv-narrowed `precommit` steps a change can affect,
  and on what; a step that only matches paths declares `paths:` in
  `Ops.Gates` instead.

  `precommit` runs these steps on the diff; `prepush` runs each of them
  whole, so a trunk push still reads the whole tree.

  | step              | runs when a changed path ...                         | on        |
  |-------------------|------------------------------------------------------|-----------|
  | `format`          | is a formatter input that still exists               | those files |
  | `package_tests`   | is under a package's `test/` or its `test.ceiling`; a changed check module runs it whole | those packages |
  | `gate_answers`    | is a `*_test.exs` under `packages/*/test`; a changed pipeline source (an `.ex` that declares `gates do`, or is gone) or the check's module runs it whole | those files |
  | `test_put_env`    | is a `*_test.exs` under `packages/*/test`, or an `.ex` under `packages/*/test/support`; a changed check module runs it whole | those files |
  | `ash_codegen`     | is under a migration-owning project's `lib/`, `priv/resource_snapshots/` or `priv/repo/migrations/`; a changed `config/` runs it whole | those projects |
  | `shellcheck`      | is a `.sh` that still exists, or is the script | those files |
  | `boundary.packages` | is a package's `lib/` file or `mix.exs`; the exemption file or the coverage check runs it whole | those packages |

  Changed paths come from `Gatehouse.ChangedFiles.list/1` against `HEAD`
  (staged and unstaged work).
  """

  @behaviour Gatehouse.Planner

  @steps ~w(format shellcheck package_tests gate_answers test_put_env ash_codegen boundary.packages)

  @format_inputs [
    ~r{\Amix\.exs\z},
    ~r{\A\.gatehouse\.exs\z},
    ~r{\Aconfig/[^/]+\.exs\z},
    ~r{\Aops/[^/]+\.exs\z},
    ~r{\Aops/(?:lib|test)/.+\.(?:ex|exs)\z}
  ]

  @package_test ~r{\A(packages/[^/]+)/(?:test/|test\.ceiling\z)}
  @package_tests_tool ~r{\Aops/(?:lib/package_tests\.ex|lib/framework_vocabulary\.ex|baselines/framework_vocabulary\.tsv)\z}

  @boundary_package ~r{\A(packages/[^/]+)/(?:lib/|mix\.exs\z)}
  @boundary_whole ~r{\A(?:ops/baselines/boundary_exemptions\.tsv|packages/gatehouse/lib/gatehouse/boundary_coverage\.ex)\z}

  @codegen_source ~r{\A(packages/(?:lagrange_platform|lagrange_model_access|lagrange_engine|lagrange_observability))/(?:lib/|priv/resource_snapshots/|priv/repo/migrations/)}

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
  def plan(step, paths, read \\ default_reader())

  def plan("format", paths, read) do
    paths
    |> Enum.filter(fn path -> Enum.any?(@format_inputs, &Regex.match?(&1, path)) end)
    |> Enum.filter(&match?({:ok, _}, read.(&1)))
    |> run_on()
  end

  def plan("shellcheck", paths, read) do
    if "ops/scripts/shellcheck.sh" in paths do
      {:run, []}
    else
      paths
      |> Enum.filter(&String.ends_with?(&1, ".sh"))
      |> Enum.filter(&match?({:ok, _}, read.(&1)))
      |> run_on()
    end
  end

  def plan("ash_codegen", paths, _read) do
    dirs = for path <- paths, [_, dir] <- [Regex.run(@codegen_source, path)], uniq: true, do: dir

    cond do
      Enum.any?(paths, &String.starts_with?(&1, "config/")) -> {:run, []}
      dirs == [] -> :skip
      true -> {:run, Enum.sort(dirs)}
    end
  end

  def plan("package_tests", paths, _read) do
    dirs = for path <- paths, [_, dir] <- [Regex.run(@package_test, path)], uniq: true, do: dir

    cond do
      Enum.any?(paths, &Regex.match?(@package_tests_tool, &1)) -> {:run, []}
      dirs == [] -> :skip
      true -> {:run, Enum.sort(dirs)}
    end
  end

  def plan("gate_answers", paths, read) do
    tests = Enum.filter(paths, &Regex.match?(@gate_answer_test, &1))

    cond do
      Enum.any?(
        paths,
        &(&1 == "packages/lagrange_engine/lib/lagrange/engine/gate_answers.ex" or
              gate_source?(&1, read))
      ) ->
        {:run, []}

      tests == [] ->
        :skip

      true ->
        {:run, tests}
    end
  end

  def plan("boundary.packages", paths, _read) do
    dirs =
      for path <- paths, [_, dir] <- [Regex.run(@boundary_package, path)], uniq: true, do: dir

    cond do
      Enum.any?(paths, &Regex.match?(@boundary_whole, &1)) -> {:run, []}
      dirs == [] -> :skip
      true -> {:run, Enum.sort(dirs)}
    end
  end

  def plan("test_put_env", paths, _read) do
    tests =
      Enum.filter(
        paths,
        &(Regex.match?(@gate_answer_test, &1) or Regex.match?(@test_support, &1))
      )

    cond do
      "ops/lib/test_put_env.ex" in paths -> {:run, []}
      tests == [] -> :skip
      true -> {:run, tests}
    end
  end

  defp gate_source?(path, read) do
    Regex.match?(@gate_source, path) and
      case read.(path) do
        {:ok, text} -> String.contains?(text, "gates do")
        {:error, _gone} -> true
      end
  end

  defp run_on([]), do: :skip
  defp run_on(argv), do: {:run, argv}

  defp default_reader do
    root = Gatehouse.ChangedFiles.root()
    &File.read(Path.join(root, &1))
  end
end
