defmodule Gatehouse.Planner.Diff do
  @moduledoc """
  The preset's planner (`testing/FR-1134`): which scoped steps a change can
  affect, and on what. Any other scope runs whole.

  | step           | runs when a changed path ...                                    | on            |
  |----------------|-----------------------------------------------------------------|---------------|
  | `format`       | is an `.ex`, `.exs` or `.heex` file that still exists, outside `deps/`, `_build/` and a `priv/` other than `priv/repo/`; a changed `.formatter.exs` runs it whole | those files |
  | `credo` | changed Elixir sources outside builds and dependencies. Config, baseline and lock changes run it whole | those files |
  | `shellcheck`   | is a `.sh`, or an extension-less file with a shell shebang, that still exists; a changed `.shellcheckrc` runs it whole | those files |
  | `test_put_env` | is a `*_test.exs` under a `test/`, or an `.ex` under a `test/support/`; a changed `.gatehouse.exs` or check runs it whole | those files |
  | `ash_codegen`  | is under an `ash_codegen: [projects:]` project's `lib/`, `priv/resource_snapshots/` or `priv/repo/migrations/`; a changed `config/` runs it whole | those projects |
  | `doc_links`    | is a doc `docs: [links:]` globs; any changed path that is gone runs it whole | those docs |
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Planner

  import Gatehouse.Planner, only: [existing: 2, narrow: 2]

  @source ~r{\.(?:ex|exs|heex)\z}
  @outside ~r{(?:\A|/)(?:deps|_build)/|(?:\A|/)priv/(?!repo/)}
  @test_file ~r{(?:\A|/)test/(?:.+/)?[^/]+_test\.exs\z}
  @test_support ~r{(?:\A|/)test/support/.+\.ex\z}

  @impl true
  def plan(scope, paths), do: plan(scope, paths, Gatehouse.Planner.reader())

  @doc """
  `:skip` when no changed path can affect the step `scope`, else `{:run,
  argv}`: the arguments that narrow it, `[]` for its usual scope. `read`
  returns a path's text, `{:error, _}` once the file is gone.
  """
  @spec plan(String.t(), [String.t()], (String.t() -> {:ok, String.t()} | {:error, term()})) ::
          :skip | {:run, [String.t()]}
  def plan("format", paths, read) do
    narrow(
      Enum.any?(paths, &(Path.basename(&1) == ".formatter.exs")),
      paths
      |> Enum.filter(&(Regex.match?(@source, &1) and not Regex.match?(@outside, &1)))
      |> existing(read)
    )
  end

  def plan("credo", paths, read) do
    files = Enum.reject(paths, &Regex.match?(~r{(?:\A|/)(?:deps|_build)/}, &1))

    if Enum.any?(files, &(Path.basename(&1) in ~w(.credo.exs .credo-baseline mix.lock))) do
      {:run, []}
    else
      files
      |> Enum.filter(&String.ends_with?(&1, [".ex", ".exs"]))
      |> Enum.reduce_while([], fn path, kept ->
        case read.(path) do
          {:ok, _} ->
            {:cont, [if(String.starts_with?(path, "-"), do: "./" <> path, else: path) | kept]}

          {:error, :enoent} ->
            {:cont, kept}

          _ ->
            {:halt, :whole}
        end
      end)
      |> case do
        :whole -> {:run, []}
        paths -> Gatehouse.Planner.run_on(Enum.reverse(paths))
      end
    end
  end

  def plan("shellcheck", paths, read) do
    narrow(
      Enum.any?(paths, &(Path.basename(&1) == ".shellcheckrc")),
      paths
      |> Enum.filter(fn path ->
        String.ends_with?(path, ".sh") or
          (Path.extname(path) == "" and Gatehouse.Shellcheck.shebang?(read.(path)))
      end)
      |> existing(read)
    )
  end

  def plan("test_put_env", paths, _read) do
    narrow(
      Enum.any?(paths, &(&1 == ".gatehouse.exs" or Path.basename(&1) == "test_put_env.ex")),
      Enum.filter(paths, &(Regex.match?(@test_file, &1) or Regex.match?(@test_support, &1)))
    )
  end

  def plan("ash_codegen", paths, _read) do
    dirs =
      for {dir, _apps} <- Gatehouse.AshCodegen.projects(),
          Enum.any?(paths, &codegen_source?(&1, dir)),
          do: dir

    narrow(Enum.any?(paths, &String.starts_with?(&1, "config/")), Enum.sort(dirs))
  end

  def plan("doc_links", paths, read) do
    case Gatehouse.DocLinks.globs(Gatehouse.Config.root()) do
      [] ->
        :skip

      globs ->
        regex = Gatehouse.Glob.to_regex(globs)

        narrow(
          Enum.any?(paths, &match?({:error, _gone}, read.(&1))),
          Enum.filter(paths, &Regex.match?(regex, &1))
        )
    end
  end

  def plan(_scope, _paths, _read), do: {:run, []}

  defp codegen_source?(path, dir) do
    Enum.any?(
      ["lib/", "priv/resource_snapshots/", "priv/repo/migrations/"],
      &String.starts_with?(path, Path.join(dir, &1))
    )
  end
end
