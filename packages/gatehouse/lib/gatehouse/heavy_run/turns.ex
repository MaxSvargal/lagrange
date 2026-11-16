defmodule Gatehouse.HeavyRun.Turns do
  @moduledoc """
  How many container scenarios of one heavy run may be inside at once
  (`testing/FR-1094`): `GATEHOUSE_DOCKER_TURNS` when set, else the smaller of
  the Docker VM's memory over `GATEHOUSE_DOCKER_SCENARIO_GIB` and half its
  CPUs, at least one. With no per-scenario memory declared the count is one
  and `docker info` is not asked. The VM's figures are read once per process.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Config

  @turns_env "GATEHOUSE_DOCKER_TURNS"
  @scenario_env "GATEHOUSE_DOCKER_SCENARIO_GIB"
  @gib 1024 * 1024 * 1024
  @timeout_ms 30_000

  @doc "The count of turn slots for this process."
  @spec count() :: pos_integer()
  def count do
    case {positive(@turns_env), positive(@scenario_env)} do
      {turns, _} when is_integer(turns) -> turns
      {nil, nil} -> 1
      {nil, per_scenario} -> fit(vm(), per_scenario)
    end
  end

  @doc """
  The memory one container scenario declares, `GATEHOUSE_DOCKER_SCENARIO_GIB`
  in bytes, or 0 when none is declared (`testing/FR-1246`).
  """
  @spec scenario_bytes() :: non_neg_integer()
  def scenario_bytes, do: (positive(@scenario_env) || 0) * @gib

  @doc false
  @spec fit({:ok, {non_neg_integer(), non_neg_integer()}} | {:error, String.t()}, pos_integer()) ::
          pos_integer()
  def fit({:ok, {memory, cpus}}, per_scenario_gib),
    do: max(1, min(div(memory, per_scenario_gib * @gib), div(cpus, 2)))

  def fit({:error, reason}, _per_scenario_gib) do
    IO.puts(:stderr, "heavy run: one docker turn, the VM's size is unknown: #{reason}")
    1
  end

  defp positive(name) do
    case Integer.parse(System.get_env(name, "")) do
      {count, ""} when count > 0 -> count
      _ -> nil
    end
  end

  defp vm do
    case :persistent_term.get({__MODULE__, :vm}, nil) do
      nil ->
        read = info()
        :persistent_term.put({__MODULE__, :vm}, read)
        read

      read ->
        read
    end
  end

  defp info do
    task = Task.async(&ask/0)

    case Task.yield(task, @timeout_ms) || Task.shutdown(task, :brutal_kill) do
      {:ok, result} -> result
      nil -> {:error, "docker info did not answer in #{div(@timeout_ms, 1000)}s"}
    end
  end

  defp ask do
    with docker when is_binary(docker) <-
           Config.override(:docker) || System.find_executable("docker"),
         {out, 0} <- System.cmd(docker, ["info", "--format", "{{.MemTotal}} {{.NCPU}}"]) do
      parse(out)
    else
      nil -> {:error, "no docker executable"}
      {out, _status} -> {:error, out |> String.trim() |> String.split("\n") |> hd()}
    end
  end

  @doc false
  @spec parse(String.t()) :: {:ok, {non_neg_integer(), non_neg_integer()}} | {:error, String.t()}
  def parse(output) do
    with [memory, cpus] <- String.split(output),
         {memory, ""} <- Integer.parse(memory),
         {cpus, ""} <- Integer.parse(cpus) do
      {:ok, {memory, cpus}}
    else
      _ -> {:error, "unreadable docker info: #{inspect(output)}"}
    end
  end
end
