defmodule Gatehouse.StepKey do
  @moduledoc """
  The input key of a gate step and the store its passes live in, shared by
  every worktree (`testing/FR-1186`, `testing/FR-1187`, `testing/FR-1343`).
  A key is a file in the `steps` directory beside the test pass store; its
  content is the warning the pass carried, empty for a clean one.

  The key reads the tree being judged, never the files on disk: one
  `git ls-tree` gives each path's mode and blob id. A step with `paths:` is
  keyed on the paths its globs match. `reads:` adds content globs (by blob id) and path-only globs (by path alone), the way a diff-scoped step names its inputs; `tree:` names why a step reads the whole tree, which is also the key of a step declaring none of the three (`gates/FR-030`). A
  step scoped by the diff (`scope:` or `plan:`) adds the base it diffs
  from and the gate's scope mode, and a step with `actor: true` adds
  `GATEHOUSE_ACTOR` and the base, since it judges a diff from the base.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{CodePath, Step}
  alias Gatehouse.Tests.{Settings, Store}

  @doc "The key store of the repository holding `root`."
  @spec store(Path.t()) :: Path.t()
  def store(root), do: Store.beside(Store.default(root), "steps")

  @doc """
  `%{name => key}` for each step of `steps` that has a key under `inputs`
  (`%{name => string | nil}`): any step but a suite and `compile` whose
  inputs are known. `opts`: `tree:` the tree being judged (default the
  working tree, `Gatehouse.Gates.tree_hash/1`), `mode:` the gate's scope
  for a diff-scoped step (`"diff"` or `"whole"`, default `"whole"`). No tree
  gives no key.
  """
  @spec keys([Step.t()], %{String.t() => String.t() | nil}, Path.t(), keyword()) :: %{
          String.t() => String.t()
        }
  def keys(steps, inputs, root, opts \\ []) do
    keyed = Enum.filter(steps, &(keyed?(&1) and is_binary(inputs[&1.name])))

    tree =
      if keyed != [], do: Keyword.get_lazy(opts, :tree, fn -> Gatehouse.Gates.tree_hash(root) end)

    with [_ | _] <- keyed,
         tree when is_binary(tree) <- tree,
         {:ok, entries} <- entries(root, tree) do
      settings = Settings.get(root)
      files = Enum.map(entries, &elem(&1, 0))
      blobs = Map.new(entries)
      whole = Enum.filter(files, &Settings.whole?(settings, &1))
      mode = Keyword.get(opts, :mode, "whole")
      base = if Enum.any?(keyed, &(diff_scoped?(&1) or &1.actor)), do: Gatehouse.Base.inputs(root)
      judging = Map.new(keyed, &{&1.name, judging(&1)})
      codes = judging |> Map.values() |> List.flatten() |> Enum.uniq() |> codes()

      Map.new(keyed, fn step ->
        build = build(judging[step.name], codes)
        files = matched(step, files, whole, tree, blobs)
        {step.name, key(step, files, inputs[step.name], build, scope(step, mode, base))}
      end)
    else
      _ -> %{}
    end
  end

  @doc "Whether `step` checks the diff from the base rather than whole files: it has `scope:` or `plan:`."
  @spec diff_scoped?(Step.t()) :: boolean()
  def diff_scoped?(%Step{scope: scope, plan: plan}), do: is_binary(scope) or is_function(plan, 1)

  @doc "`{:ok, warning}` when `key` holds a recorded pass (`nil` for a clean one), else `:none`, also when the store cannot be read."
  @spec recorded(Path.t() | nil, String.t() | nil) :: {:ok, String.t() | nil} | :none
  def recorded(_store, nil), do: :none
  def recorded(nil, _key), do: :none

  def recorded(store, key) do
    case File.read(Path.join(store, key)) do
      {:ok, ""} -> {:ok, nil}
      {:ok, warning} -> {:ok, warning}
      {:error, _} -> :none
    end
  end

  @doc "Records a pass, with its warning, under `key`; a store that cannot be written records nothing."
  @spec record(Path.t(), String.t(), String.t() | nil) :: :ok
  def record(store, key, warning) do
    text = String.replace(warning || "", ~r/\s*[\n\t]\s*/, " ")

    with :ok <- File.mkdir_p(store),
         :ok <- File.write(Path.join(store, key), text) do
      :ok
    else
      {:error, reason} ->
        Mix.shell().error("step key not recorded: #{:file.format_error(reason)}")
        :ok
    end
  end

  @doc "Removes the pass recorded under `key`."
  @spec drop(Path.t(), String.t()) :: :ok
  def drop(store, key) do
    _ = File.rm(Path.join(store, key))
    :ok
  end

  defp keyed?(%Step{suites: false, name: name}), do: name != "compile"
  defp keyed?(_step), do: false

  @doc false
  # Each path of `tree` with its mode and blob id (`"100644 <blob>"`), sorted;
  # `Gatehouse.ProjectKey` reads the same listing.
  @spec entries(Path.t(), String.t()) :: {:ok, [{Path.t(), String.t()}]} | :error
  def entries(root, tree) do
    case System.cmd("git", ["ls-tree", "-r", "-z", "--full-tree", tree],
           cd: root,
           stderr_to_stdout: true
         ) do
      {out, 0} ->
        entries =
          for line <- String.split(out, <<0>>, trim: true),
              [meta, path] = String.split(line, "\t", parts: 2),
              [mode, _type, blob] = String.split(meta, " ") do
            {path, mode <> " " <> blob}
          end

        {:ok, Enum.sort(entries)}

      _ ->
        :error
    end
  end

  # The parts a step's key reads (`gates/FR-030`): the tree itself for a
  # step with neither `paths:` nor `reads:` (`tree:` only says why), else
  # `[path, blob]` for each file its `paths:` and the content globs of
  # `reads:` match and for the files that make every step whole, then the
  # paths alone of the files its path-only globs match.
  defp matched(%Step{paths: paths, reads: nil}, _files, _whole, tree, _blobs)
       when not is_list(paths),
       do: ["tree", tree]

  defp matched(%Step{paths: paths, reads: reads}, files, whole, _tree, blobs) do
    reads = reads || []
    content = Gatehouse.Glob.to_regex(List.wrap(paths) ++ List.wrap(reads[:content]))

    by_content =
      files
      |> Enum.filter(&Regex.match?(content, &1))
      |> Enum.concat(whole)
      |> Enum.uniq()
      |> Enum.sort()
      |> Enum.flat_map(&[&1, blobs[&1]])

    case List.wrap(reads[:paths]) do
      [] ->
        by_content

      globs ->
        regex = Gatehouse.Glob.to_regex(globs)
        by_content ++ ["paths" | Enum.filter(files, &Regex.match?(regex, &1))]
    end
  end

  # A diff-scoped step reads the base and the gate's scope; a step judged
  # per actor judges a diff from the base too, so it reads the base and the
  # actor.
  defp scope(%Step{actor: actor} = step, mode, base) do
    scoped = if diff_scoped?(step), do: ["scope", step.scope || "plan", mode], else: []
    judged = if actor, do: ["actor", Gatehouse.Config.env("GATEHOUSE_ACTOR") || ""], else: []
    if scoped != [] or actor, do: scoped ++ judged ++ ["base", base || ""], else: []
  end

  defp key(step, files, inputs, build, scope) do
    parts = [step.name | files] ++ [inputs | scope] ++ build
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

  # `%{module => code}` for `modules`. A module not loaded yet is read from
  # the beam file the code server would load, not loaded: loading every
  # module of an application asks the code server once or twice for each,
  # and under load those requests pass a test's timeout.
  @doc false
  @spec codes([module()]) :: %{module() => binary() | String.t()}
  def codes(modules) do
    beams =
      if Enum.all?(modules, &:erlang.module_loaded/1), do: %{}, else: CodePath.beams()

    modules
    |> Task.async_stream(&{&1, code(&1, beams)}, ordered: false, timeout: :infinity)
    |> Map.new(fn {:ok, pair} -> pair end)
  end

  # A module's code is the content of its source file: each worktree
  # compiles its own copy, and a module that holds its own path (`__DIR__`)
  # compiles to other bytes in each. A module with no readable source counts
  # by its compiled md5. A beam file that cannot be read is left to the code
  # server, as before.
  defp code(module, beams) do
    with false <- :erlang.module_loaded(module),
         {:ok, path} <- Map.fetch(beams, Atom.to_string(module)),
         {:ok, info} <- CodePath.compile_info(path),
         {:ok, md5} <- CodePath.md5(path) do
      source(info[:source]) || md5
    else
      _ -> loaded_code(module)
    end
  end

  defp loaded_code(module) do
    case Code.ensure_loaded(module) do
      {:module, _} -> source(module.module_info(:compile)[:source]) || module.module_info(:md5)
      {:error, reason} -> "unloaded #{inspect(module)} #{reason}"
    end
  end

  defp source(source) do
    with source when is_list(source) <- source,
         {:ok, text} <- File.read(source) do
      :crypto.hash(:sha256, text)
    else
      _ -> nil
    end
  end
end
