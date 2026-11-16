defmodule Gatehouse.StepKey do
  @moduledoc """
  The content key of a step with `paths:` and the store its passes live in,
  shared by every worktree (`testing/FR-1186`, `testing/FR-1187`). A key is a
  file in the `steps` directory beside the test pass store; its content is
  the warning the pass carried, empty for a clean one.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Step
  alias Gatehouse.Tests.{Settings, Store}

  @doc "The key store of the repository holding `root`."
  @spec store(Path.t()) :: Path.t()
  def store(root), do: Store.beside(Store.default(root), "steps")

  @doc """
  `%{name => key}` for each step of `steps` that has a key under `inputs`
  (`%{name => string | nil}`): a step with `paths:` and no `scope:`, not a
  suite and not `compile`, whose inputs are known.
  """
  @spec keys([Step.t()], %{String.t() => String.t() | nil}, Path.t()) :: %{
          String.t() => String.t()
        }
  def keys(steps, inputs, root) do
    keyed = Enum.filter(steps, &(keyed?(&1) and is_binary(inputs[&1.name])))

    if keyed == [] do
      %{}
    else
      files = files(root)
      settings = Settings.get(root)
      whole = files |> Enum.filter(&Settings.whole?(settings, &1)) |> MapSet.new()

      matched =
        Map.new(keyed, fn step ->
          regex = Gatehouse.Glob.to_regex(step.paths)
          {step.name, Enum.filter(files, &(Regex.match?(regex, &1) or &1 in whole))}
        end)

      digests = digests(matched |> Map.values() |> List.flatten() |> Enum.uniq(), root)
      judging = Map.new(keyed, &{&1.name, judging(&1)})
      codes = judging |> Map.values() |> List.flatten() |> Enum.uniq() |> codes()

      Map.new(keyed, fn step ->
        build = build(judging[step.name], codes)
        {step.name, key(step, matched[step.name], digests, inputs[step.name], build)}
      end)
    end
  end

  @doc "`{:ok, warning}` when `key` holds a recorded pass (`nil` for a clean one), else `:none`."
  @spec recorded(Path.t(), String.t() | nil) :: {:ok, String.t() | nil} | :none
  def recorded(_store, nil), do: :none

  def recorded(store, key) do
    case File.read(Path.join(store, key)) do
      {:ok, ""} -> {:ok, nil}
      {:ok, warning} -> {:ok, warning}
      {:error, _} -> :none
    end
  end

  @doc "Records a pass, with its warning, under `key`."
  @spec record(Path.t(), String.t(), String.t() | nil) :: :ok
  def record(store, key, warning) do
    File.mkdir_p!(store)
    File.write!(Path.join(store, key), String.replace(warning || "", ~r/\s*[\n\t]\s*/, " "))
  end

  @doc "Removes the pass recorded under `key`."
  @spec drop(Path.t(), String.t()) :: :ok
  def drop(store, key) do
    _ = File.rm(Path.join(store, key))
    :ok
  end

  defp keyed?(%Step{paths: paths, scope: nil, suites: false, name: name}),
    do: is_list(paths) and name != "compile"

  defp keyed?(_step), do: false

  defp files(root) do
    {out, 0} = System.cmd("git", ~w(ls-files -z --cached --others --exclude-standard), cd: root)
    out |> String.split(<<0>>, trim: true) |> Enum.uniq() |> Enum.sort()
  end

  defp digests(paths, root) do
    paths
    |> Task.async_stream(&{&1, digest(Path.join(root, &1))}, ordered: false, timeout: :infinity)
    |> Map.new(fn {:ok, pair} -> pair end)
  end

  defp digest(path) do
    case File.read(path) do
      {:ok, content} -> :crypto.hash(:sha256, content)
      {:error, reason} -> "missing #{reason}"
    end
  end

  defp key(step, paths, digests, inputs, build) do
    files = Enum.flat_map(paths, &[&1, digests[&1]])
    parts = [step.name | files] ++ [inputs | build]
    :crypto.hash(:sha256, Enum.intersperse(parts, <<0>>)) |> Base.encode16(case: :lower)
  end

  # The code that judges a step: every module of the application that defines the
  # check and the run function, or the module alone outside one.
  defp judging(%Step{check: check, run: run}) do
    {:module, run_module} = Function.info(run, :module)

    [check, run_module]
    |> Enum.reject(&is_nil/1)
    |> Enum.flat_map(&modules/1)
    |> Enum.uniq()
  end

  defp modules(module) do
    case Application.get_application(module) do
      nil -> [module]
      app -> Enum.sort(Application.spec(app, :modules) || [module])
    end
  end

  # The build of `modules`: the distinct digests of their code under this
  # Elixir and OTP.
  defp build(modules, codes) do
    digests = modules |> Enum.map(&codes[&1]) |> Enum.uniq() |> Enum.sort()
    [System.version(), System.otp_release() | digests]
  end

  defp codes(modules) do
    modules
    |> Task.async_stream(&{&1, code(&1)}, ordered: false, timeout: :infinity)
    |> Map.new(fn {:ok, pair} -> pair end)
  end

  # A module's code is the content of its source file: each worktree
  # compiles its own copy, and a module that holds its own path (`__DIR__`)
  # compiles to other bytes in each. A module with no readable source counts
  # by its compiled md5.
  defp code(module) do
    case Code.ensure_loaded(module) do
      {:module, _} -> source(module) || module.module_info(:md5)
      {:error, reason} -> "unloaded #{inspect(module)} #{reason}"
    end
  end

  defp source(module) do
    with source when is_list(source) <- module.module_info(:compile)[:source],
         {:ok, text} <- File.read(source) do
      :crypto.hash(:sha256, text)
    else
      _ -> nil
    end
  end
end
