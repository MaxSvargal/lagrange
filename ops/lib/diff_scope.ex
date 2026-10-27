defmodule Ops.DiffScope do
  @moduledoc """
  Which content-read or argv-narrowed `precommit` steps a change can affect,
  and on what; a step that only matches paths declares `paths:` in
  `Ops.Gates` instead.

  `precommit` runs these steps on the diff; `prepush` runs each of them
  whole, so a trunk push still reads the whole tree.

  | step              | runs when a changed path ...                         | on        |
  |-------------------|------------------------------------------------------|-----------|
  | `gettext`         | is a `.heex`, `.po` or `.pot`, or an `.ex`/`.exs` that calls `gettext`, `dgettext`, `ngettext` or `dngettext` (or is gone) | the app |
  | `format`          | is a formatter input that still exists               | those files |
  | `lint.comments`   | is under `apps/*/lib`, `apps/*/test`, `config/` or `.githooks/`, or a `mix.exs`; a changed `prose.ceiling` runs it whole | those paths |
  | `lint.examples`   | is an `.ex` under `apps/*/lib` or `packages/*/lib`; a changed `untested.ceiling` or `*_examples_test.exs` runs it whole | those files |
  | `package_tests`   | is under a package's `test/` or its `test.ceiling`; a changed check module runs it whole | those packages |
  | `product_tests`   | is an app's `test/**/*.exs`, `test.ceiling` or `overlap.baseline`, a living spec or an active delta, the unlinked-scenario baseline, or a test or source file of any app or package; a changed check module adds `--all` | those files |
  | `gate_answers`    | is a `*_test.exs` under `apps/*/test`, `packages/*/test`; a changed pipeline source (an `.ex` that declares `gates do`, or is gone) or the check's module runs it whole | those files |
  | `test_put_env`    | is a `*_test.exs` under `apps/*/test`, `packages/*/test`, or an `.ex` under `apps/*/test/support` or `packages/*/test/support`; a changed check module runs it whole | those files |
  | `ash_codegen`     | is under a migration-owning project's `lib/`, `priv/resource_snapshots/` or `priv/repo/migrations/`; a changed `config/` runs it whole | those projects |
  | `shellcheck`      | is a `.sh` that still exists, or is the script | those files |
  | `boundary.packages` | is a package's `lib/` file or `mix.exs`; the exemption file or the coverage check runs it whole | those packages |

  A deleted `.ex`/`.exs` triggers `gettext`: its msgids may have left the
  catalogue, and its text is gone. Changed paths come from
  `Gatehouse.ChangedFiles.list/1` against `HEAD` (staged and unstaged work).
  """

  @behaviour Gatehouse.Planner

  @steps ~w(gettext format lint.comments lint.examples shellcheck package_tests product_tests gate_answers test_put_env ash_codegen boundary.packages)

  @gettext_call ~r/\b(?:d|n|dn|p|dp|pn|dpn)?gettext(?:_noop)?\b/

  # The formatter's inputs: `.formatter.exs` at the root and in each app.
  @format_inputs [
    ~r{\Amix\.exs\z},
    ~r{\Aconfig/[^/]+\.exs\z},
    ~r{\Aapps/[^/]+/[^/]+\.(?:ex|exs|heex)\z},
    ~r{\Aapps/[^/]+/(?:config|dev|lib|test)/.+\.(?:ex|exs|heex)\z},
    ~r{\Aapps/axonn/priv/[^/]+/seeds\.exs\z},
    ~r{\Aapps/axonn/priv/[^/]+/migrations/.+\.exs\z}
  ]

  @lint_comments ~r{\A(?:apps/[^/]+/(?:lib|test)/|config/|\.githooks/|mix\.exs\z|apps/[^/]+/mix\.exs\z)}

  @lib_source ~r{\A(?:apps|packages)/[^/]+/lib/.+\.ex\z}

  @untested_ceiling ~r{\Aapps/[^/]+/untested\.ceiling\z}

  @package_test ~r{\A(packages/[^/]+)/(?:test/|test\.ceiling\z)}
  @package_tests_tool ~r{\Aops/(?:lib/package_tests\.ex|lib/framework_vocabulary\.ex|baselines/framework_vocabulary\.tsv)\z}

  @product_test ~r{\Aapps/(?:axonn|axonn_web|axonn_admin)/(?:test/.+\.exs|test\.ceiling|overlap\.baseline)\z}
  @product_tests_tool ~r{\Aops/lib/(?:product_tests|package_tests)\.ex\z}
  @scenario_input ~r{\A(?:openspec/specs/|openspec/changes/(?!archive/)[^/]+/specs/|ops/baselines/unlinked_scenarios\.baseline\z|(?:apps|packages)/[^/]+/(?:test|lib|dev|priv/repo)/)}

  @boundary_package ~r{\A(packages/[^/]+)/(?:lib/|mix\.exs\z)}
  @boundary_whole ~r{\A(?:ops/baselines/boundary_exemptions\.tsv|packages/gatehouse/lib/gatehouse/boundary_coverage\.ex)\z}

  @codegen_source ~r{\A(packages/(?:lagrange_platform|lagrange_model_access|lagrange_engine|lagrange_observability)|apps/axonn)/(?:lib/|priv/resource_snapshots/|priv/repo/migrations/)}

  @gate_answer_test ~r{\A(?:apps|packages)/[^/]+/test/.+_test\.exs\z}
  @test_support ~r{\A(?:apps|packages)/[^/]+/test/support/.+\.ex\z}
  @gate_source ~r{\A(?:(?:apps|packages)/[^/]+/(?:lib|dev|test/support)/.+\.ex\z)}

  @companion ~r{\Aapps/[^/]+/test/.+_examples_test\.exs\z}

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

  def plan("gettext", paths, read) do
    if Enum.any?(paths, &gettext_trigger?(&1, read)), do: {:run, []}, else: :skip
  end

  def plan("format", paths, read) do
    paths
    |> Enum.filter(fn path -> Enum.any?(@format_inputs, &Regex.match?(&1, path)) end)
    |> Enum.filter(&match?({:ok, _}, read.(&1)))
    |> run_on()
  end

  def plan("lint.comments", paths, _read) do
    if Enum.any?(paths, &Regex.match?(~r{\Aapps/[^/]+/prose\.ceiling\z}, &1)) do
      {:run, []}
    else
      paths
      |> Enum.filter(&Regex.match?(@lint_comments, &1))
      |> Enum.flat_map(&["--path", &1])
      |> run_on()
    end
  end

  def plan("lint.examples", paths, read) do
    if Enum.any?(paths, &(Regex.match?(@untested_ceiling, &1) or Regex.match?(@companion, &1))) do
      {:run, []}
    else
      paths
      |> Enum.filter(&(Regex.match?(@lib_source, &1) and match?({:ok, _}, read.(&1))))
      |> Enum.flat_map(&["--path", &1])
      |> run_on()
    end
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

  def plan("product_tests", paths, _read) do
    tests =
      Enum.filter(paths, &(Regex.match?(@product_test, &1) or Regex.match?(@scenario_input, &1)))

    cond do
      Enum.any?(paths, &Regex.match?(@product_tests_tool, &1)) -> {:run, ["--all" | tests]}
      tests == [] -> :skip
      true -> {:run, tests}
    end
  end

  def plan("gate_answers", paths, read) do
    tests = Enum.filter(paths, &Regex.match?(@gate_answer_test, &1))

    cond do
      Enum.any?(
        paths,
        &(&1 == "packages/lagrange_engine/lib/lagrange/engine/gate_answers.ex" or gate_source?(&1, read))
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

  @doc "Whether one changed path makes the gettext catalogue worth checking."
  def gettext_trigger?(path, read) do
    case Path.extname(path) do
      ext when ext in ~w(.heex .po .pot) ->
        true

      ext when ext in ~w(.ex .exs) ->
        case read.(path) do
          {:ok, text} -> Regex.match?(@gettext_call, text)
          {:error, _gone} -> true
        end

      _ ->
        false
    end
  end

  defp run_on([]), do: :skip
  defp run_on(argv), do: {:run, argv}

  defp default_reader do
    root = Gatehouse.ChangedFiles.root()
    &File.read(Path.join(root, &1))
  end
end
