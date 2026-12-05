defmodule Gatehouse.FailFast do
  @moduledoc """
  The stop of a push gate's waiting heavy work at its first failure
  (`testing/FR-1123`). The gate opens it over its run; a failed lane or step
  trips it, which writes a file the gate's tier lanes find in their
  environment, so a `Gatehouse.HeavyRun.turn/2` waiting in another process
  is cancelled. A run that keeps going (`Gatehouse.Reds.keep_going?/1`) opens it untrippable. Only the run
  that opened it trips it: a run in a lane's suite has none open.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Config

  @env "GATEHOUSE_FAIL_FAST"

  @doc "Runs `fun` with the stop of `gate`'s run at `root` open."
  @spec with_open(Path.t(), atom(), (-> result)) :: result when result: term()
  def with_open(root, gate, fun) do
    path =
      Path.join(
        System.tmp_dir!(),
        "gatehouse-red-#{System.pid()}-#{System.unique_integer([:positive])}"
      )

    keep_going? = Gatehouse.Reds.keep_going?()
    run = %{path: path, root: root, gate: gate, keep_going?: keep_going?}

    try do
      Config.with_scoped(:fail_fast, run, fun)
    after
      File.rm_rf(path)
    end
  end

  @doc "Stops the heavy work that has not started, until `clear/1`, naming `source`."
  @spec trip(String.t()) :: :ok
  def trip(source) do
    with %{keep_going?: false, path: path} <- run() do
      File.mkdir_p!(path)
      File.write!(Path.join(path, name(source)), source)
    end

    :ok
  end

  @doc "Takes back the failures of `sources`, which turned out to block nothing."
  @spec clear([String.t()]) :: :ok
  def clear(sources) do
    with %{path: path} <- run(), do: Enum.each(sources, &File.rm(Path.join(path, name(&1))))
    :ok
  end

  @doc "What failed first, or nil while nothing of the gate's run has."
  @spec red() :: String.t() | nil
  def red do
    with path when is_binary(path) <- path(),
         {:ok, [_ | _] = names} <- File.ls(path) do
      Enum.find_value(Enum.sort_by(names, &mtime(path, &1)), &read(path, &1))
    else
      _ -> nil
    end
  end

  @doc "The environment that lets a tier lane's process see `red/0`; unset for any other lane."
  @spec lane_env([{String.t(), String.t()}]) :: [{String.t(), String.t() | nil}]
  def lane_env(env) do
    heavy? = List.keymember?(env, "GATEHOUSE_TIER_SCENARIOS", 0)
    [{@env, if(heavy?, do: with(%{path: path} <- run(), do: path))}]
  end

  @doc """
  Prints a failed lane's step, name and first failing test, and appends a
  `lane_red` event with them, when the gate's run is open.
  """
  @spec lane_red(String.t(), String.t() | nil) :: :ok
  def lane_red(lane, test) do
    with %{root: root, gate: gate} <- run() do
      step = Config.override(:gate_step) || "tests"
      [file | _] = String.split(test || "", ":")

      data =
        for {key, value} <- [step: step, lane: lane, file: file, test: test],
            value not in [nil, ""],
            into: %{"gate" => Gatehouse.Events.key(to_string(gate))},
            do: {to_string(key), Gatehouse.Events.key(value)}

      with {:error, line} <-
             Gatehouse.Events.append(root, "lane_red", data, source: to_string(gate)),
           do: Mix.shell().error(line)

      Mix.shell().error("red: #{step}: lane #{lane} failed#{if test, do: ", first in #{test}"}")
    end

    :ok
  end

  defp run, do: Config.override(:fail_fast)

  defp path do
    case run() do
      %{path: path} -> path
      _none -> Config.env(@env)
    end
  end

  defp name(source), do: source |> String.replace(~r/[^\w.-]+/, "_")

  defp mtime(path, name) do
    case File.stat(Path.join(path, name), time: :posix) do
      {:ok, stat} -> stat.mtime
      {:error, _} -> :infinity
    end
  end

  defp read(path, name) do
    case File.read(Path.join(path, name)) do
      {:ok, source} -> source
      {:error, _} -> nil
    end
  end
end
