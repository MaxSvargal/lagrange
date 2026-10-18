defmodule Axonn.Engine.Executor.Recording.Fixtures do
  @moduledoc """
  A golden set's exported recordings replayed with no credential and no
  network (`agents/FR-423/S2`, `agents/FR-423/S3`): the newest `v<n>`
  directory of a set, each item and arm started again in the house tenant in
  `replay`, its recordings imported first, its outcome compared with the
  recorded one. Keys name their tenant, so the runs start in a tenant with
  the recorded house tenant's id, made when the database has none.
  """
  require Ash.Query

  alias Axonn.Engine.Evals.Replays
  alias Axonn.Engine.Evals.Replays.Rerun
  alias Axonn.Engine.Executor.Recording
  alias Axonn.Engine.Harness
  alias Axonn.Engine.Roles.Model
  alias Axonn.Engine.RunEvent

  @manifest "manifest.json"

  @type miss :: %{item: String.t(), arm: :a | :b, keys: [String.t()]}

  @doc "The manifest file a set version's directory holds."
  @spec manifest_name() :: String.t()
  def manifest_name, do: @manifest

  @doc """
  Replays the newest version under `set_dir`. `opts`: `network: :deny`
  swaps the delegated driver for one that raises; `prompt_override:` edits
  every prompt before its key is taken. Answers each item's outcome beside
  its recorded one, or every miss.
  """
  @spec replay(String.t(), keyword()) :: {:ok, %{items: [map()]}} | {:error, [miss()]}
  def replay(set_dir, opts \\ []) do
    dir = newest(set_dir)
    manifest = dir |> Path.join(@manifest) |> File.read!() |> Jason.decode!()
    tenant_id = tenant(manifest["tenant_id"])

    with_settings(opts, fn ->
      started = Enum.map(manifest["items"], &start(tenant_id, dir, &1))
      started |> Enum.map(fn {_entry, run} -> run.id end) |> Rerun.await()
      report(started)
    end)
  end

  @doc "The prompt as a fixture replay's `prompt_override:` edits it."
  @spec prompt(term()) :: term()
  def prompt(prompt) when is_binary(prompt) do
    case Axonn.Config.get_env(:axonn_engine, __MODULE__, [])[:prompt_override] do
      edit when is_function(edit, 1) -> edit.(prompt)
      _none -> prompt
    end
  end

  def prompt(prompt), do: prompt

  defp tenant(id), do: Axonn.Engine.Tenants.ensure(id, "Golden set #{String.slice(id, 0, 8)}")

  defp newest(set_dir) do
    set_dir
    |> File.ls!()
    |> Enum.flat_map(fn name ->
      case Regex.run(~r/^v(\d+)$/, name) do
        [_, n] -> [{String.to_integer(n), name}]
        nil -> []
      end
    end)
    |> Enum.max()
    |> then(fn {_n, name} -> Path.join(set_dir, name) end)
  end

  defp start(tenant_id, dir, entry) do
    spec = Rerun.load(entry["spec"])
    name = "fixtures/#{entry["item"]}/#{entry["arm"]}/#{System.unique_integer([:positive])}"

    {:ok, run} =
      Rerun.admit(tenant_id, name, spec, %{executor_mode: :replay, origin: :replay})

    for file <- Path.wildcard(Path.join([dir, entry["item"], entry["arm"], "*.json"])),
        do: {:ok, _recording} = Recording.import(run, file |> File.read!() |> Jason.decode!())

    :ok = Rerun.enqueue(run, spec)
    {entry, run}
  end

  defp report(started) do
    outcomes = Enum.map(started, fn {entry, run} -> {entry, run, Replays.outcome(run.id)} end)

    misses =
      for {entry, run, %{terminal_cause: :recording_missing}} <- outcomes, do: miss(entry, run)

    case misses do
      [] -> {:ok, %{items: Enum.map(outcomes, &item/1)}}
      misses -> {:error, misses}
    end
  end

  defp item({entry, run, outcome}) do
    %{
      item: entry["item"],
      arm: arm(entry["arm"]),
      run_id: run.id,
      state: outcome.state,
      recorded_state: String.to_existing_atom(entry["state"]),
      terminal_cause: outcome.terminal_cause,
      recorded_terminal_cause:
        entry["terminal_cause"] && String.to_existing_atom(entry["terminal_cause"]),
      artifact_keys: outcome.artifact_keys,
      recorded_artifact_keys: entry["artifact_keys"],
      verdicts: outcome.verdict,
      recorded_verdicts: entry["verdicts"]
    }
  end

  defp miss(entry, run) do
    keys =
      RunEvent
      |> Ash.Query.filter(run_id == ^run.id and kind == :terminal)
      |> Ash.read!(tenant: run.tenant_id, authorize?: false)
      |> Enum.flat_map(fn %{payload: payload} ->
        detail = payload["detail"] || payload[:detail] || %{}
        List.wrap(detail["key"] || detail[:key])
      end)

    %{item: entry["item"], arm: arm(entry["arm"]), keys: keys}
  end

  defp arm("a"), do: :a
  defp arm("b"), do: :b

  defp with_settings(opts, fun) do
    model = Axonn.Config.get_env(:axonn_engine, Model, [])
    fixtures = Axonn.Config.get_env(:axonn_engine, __MODULE__)

    if opts[:network] == :deny,
      do:
        Application.put_env(
          :axonn_engine,
          Model,
          Keyword.put(model, :delegated_driver, Harness.offline_driver())
        )

    if edit = opts[:prompt_override],
      do: Application.put_env(:axonn_engine, __MODULE__, prompt_override: edit)

    try do
      fun.()
    after
      Application.put_env(:axonn_engine, Model, model)

      if fixtures,
        do: Application.put_env(:axonn_engine, __MODULE__, fixtures),
        else: Application.delete_env(:axonn_engine, __MODULE__)
    end
  end
end
