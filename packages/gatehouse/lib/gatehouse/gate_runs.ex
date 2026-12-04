defmodule Gatehouse.GateRuns do
  @moduledoc """
  A running gate's record (`observability/FR-039`): one file under the
  checkout's `gatehouse/gate-runs/`, with the gate, repository, change,
  lane and start, from the run's start to its end whatever its outcome. A
  loop host's state reporter sends each one as `gate.run`.
  """
  @moduledoc tier: :public

  alias Gatehouse.Events

  @doc "The directory of running gate records for the checkout at `root`, or nil outside git."
  @spec dir(Path.t()) :: Path.t() | nil
  def dir(root) do
    with path when is_binary(path) <- Events.path(root),
         do: Path.join(Path.dirname(path), "gate-runs")
  end

  @doc "Runs `fun` while a record of the `gate` run in `root` exists; returns what `fun` returns."
  @spec hold(Path.t(), atom() | String.t(), (-> result)) :: result when result: term()
  def hold(root, gate, fun) do
    file = put(root, gate)

    try do
      fun.()
    after
      if file, do: File.rm(file)
    end
  end

  defp put(root, gate) do
    with dir when is_binary(dir) <- dir(root),
         :ok <- File.mkdir_p(dir) do
      id = Base.encode16(:crypto.strong_rand_bytes(6), case: :lower)
      context = Events.context(root)
      file = Path.join(dir, id <> ".json")

      record = %{
        "id" => id,
        "gate" => to_string(gate),
        "repo" => context["repo"] |> to_string() |> Path.basename(),
        "change" => context["change"],
        "lane" => context["lane"],
        "since" => DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()
      }

      case File.write(file, JSON.encode!(record)) do
        :ok -> file
        {:error, _reason} -> nil
      end
    else
      _ -> nil
    end
  end
end
