defmodule Gatehouse.Planner do
  @moduledoc """
  Decides, from the changed paths, whether a scoped step runs and with which
  arguments: `:skip`, or `{:run, argv}`. The project names its planner under
  `planner:` in `.gatehouse.exs`; `Gatehouse.Planner.Whole` runs every step
  whole.
  """
  @moduledoc tier: :extension

  @callback plan(scope :: String.t(), changed :: [Path.t()]) :: :skip | {:run, [String.t()]}

  @doc "Whether `step` is scoped by the diff: it declares `paths:` or a `scope:`."
  def scoped?(%Gatehouse.Step{paths: paths, scope: scope}), do: is_list(paths) or is_binary(scope)

  @doc """
  `:skip` or `{:run, argv}` for `step` on the `changed` paths: a step with
  `paths:` runs, whole, when a changed path matches one of its globs; a step
  with a `scope:` asks `planner`; any other step runs whole.
  """
  @spec plan(Gatehouse.Step.t(), [Path.t()], (String.t(), [Path.t()] ->
                                                :skip | {:run, [String.t()]})) ::
          :skip | {:run, [String.t()]}
  def plan(%Gatehouse.Step{paths: paths}, changed, _planner) when is_list(paths) do
    regex = Gatehouse.Glob.to_regex(paths)
    if Enum.any?(changed, &Regex.match?(regex, &1)), do: {:run, []}, else: :skip
  end

  def plan(%Gatehouse.Step{scope: scope}, changed, planner) when is_binary(scope),
    do: planner.(scope, changed)

  def plan(_step, _changed, _planner), do: {:run, []}

  @doc "`:skip` for no arguments, else `{:run, argv}`."
  @spec run_on([String.t()]) :: :skip | {:run, [String.t()]}
  def run_on([]), do: :skip
  def run_on(argv), do: {:run, argv}

  @doc "`{:run, []}` when `whole?`, else `run_on(selected)`."
  @spec narrow(boolean(), [String.t()]) :: :skip | {:run, [String.t()]}
  def narrow(true, _selected), do: {:run, []}
  def narrow(false, selected), do: run_on(selected)

  @doc "The first capture of `pattern` in each of `paths` it matches, distinct and sorted."
  @spec captures([String.t()], Regex.t()) :: [String.t()]
  def captures(paths, pattern) do
    Enum.sort(
      for path <- paths, [_, capture | _] <- [Regex.run(pattern, path)], uniq: true, do: capture
    )
  end

  @doc "The `paths` `read` still finds."
  @spec existing([String.t()], (String.t() -> {:ok, String.t()} | {:error, term()})) ::
          [String.t()]
  def existing(paths, read), do: Enum.filter(paths, &match?({:ok, _}, read.(&1)))

  @doc "Reads a changed path from the repository root: `{:ok, text}`, or `{:error, _}` once it is gone."
  @spec reader() :: (String.t() -> {:ok, String.t()} | {:error, File.posix()})
  def reader do
    root = Gatehouse.Config.override(:root) || Gatehouse.ChangedFiles.root()
    &File.read(Path.join(root, &1))
  end

  @doc """
  The configured planner as a function: `planner:`, else
  `Gatehouse.Planner.Diff` under a `gates: [preset:]`, else
  `Gatehouse.Planner.Whole`.
  """
  def function(config) do
    module = Keyword.get_lazy(config, :planner, fn -> default(config[:gates]) end)
    &module.plan/2
  end

  defp default(gates) when is_list(gates),
    do: if(gates[:preset], do: Gatehouse.Planner.Diff, else: Gatehouse.Planner.Whole)

  defp default(_gates), do: Gatehouse.Planner.Whole
end

defmodule Gatehouse.Planner.Whole do
  @moduledoc "The planner that runs every step whole."
  @behaviour Gatehouse.Planner

  @impl true
  def plan(_scope, _changed), do: {:run, []}
end
