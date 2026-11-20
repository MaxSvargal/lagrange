defmodule Gatehouse.OpenSpec.Metrics.Landed do
  @moduledoc """
  The `task_landed` events of `verification/FR-1354`: `record/4` appends
  one per task a landing moved onto the base, and `landings/2` reads them
  back as the landing commits `Gatehouse.OpenSpec.Metrics` counts.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Metrics
  alias Gatehouse.OpenSpec.Metrics.History

  @approved "^status:[[:space:]]*approved[[:space:]]*$"

  @doc """
  Appends one `task_landed` event per task ticked by the first-parent
  commits `old..new` at `root`: repository, change, task, landed commit,
  lane and the change's approval time. `opts` go to `Gatehouse.Events.append/4`.
  """
  @spec record(Path.t(), String.t() | nil, String.t(), keyword()) :: :ok | {:error, String.t()}
  def record(root, old, new, opts \\ []) do
    range = if old in [nil, ""], do: new, else: "#{old}..#{new}"

    with {:ok, commits} <- History.read(root, range) do
      repo = Gatehouse.Events.context(root)["repo"]

      results =
        for commit <- commits,
            Metrics.landing?(commit),
            {change, task} <- commit.ticks do
          data = %{
            "repo" => repo,
            "commit" => commit.sha,
            "approved_at" => approved_at(root, new, change)
          }

          context =
            Map.reject(
              %{"change" => change, "task" => task, "lane" => commit.lane},
              &is_nil(elem(&1, 1))
            )

          Gatehouse.Events.append(
            root,
            "task_landed",
            data,
            Keyword.merge([source: "land", context: context], opts)
          )
        end

      Enum.find(results, :ok, &(&1 != :ok))
    end
  end

  defp approved_at(root, rev, change) do
    paths = [
      "openspec/changes/#{change}/.openspec.yaml",
      ":(glob)openspec/changes/archive/*-#{change}/.openspec.yaml"
    ]

    args =
      ~w(log --first-parent --diff-merges=first-parent --reverse --format=%cI -G) ++
        [@approved, rev, "--"] ++ paths

    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> out |> String.split("\n", trim: true) |> List.first()
      _ -> nil
    end
  end

  @doc """
  The landings the `task_landed` events name, one per landed commit with
  its tasks, or `nil` when there are none. A commit `history` holds keeps
  its person's accept.
  """
  @spec landings([map()], [Metrics.commit()]) :: [map()] | nil
  def landings(events, history) do
    rows =
      for %{"kind" => "task_landed", "data" => %{"commit" => sha} = data} = e <- events,
          is_binary(sha) and sha != "",
          change = e["change"] || data["change"],
          task = e["task"] || data["task"],
          is_binary(change) and is_binary(task),
          at = Metrics.at(e),
          do: {sha, at, e["lane"], {change, task}, time(data["approved_at"])}

    case rows do
      [] -> nil
      rows -> rows |> Enum.group_by(&elem(&1, 0)) |> Enum.map(&landing(&1, history))
    end
  end

  defp landing({sha, [{_, at, lane, _, _} | _] = rows}, history) do
    ticks = rows |> Enum.map(&elem(&1, 3)) |> Enum.uniq()

    approved_at =
      rows
      |> Enum.map(&elem(&1, 4))
      |> Enum.reject(&is_nil/1)
      |> Enum.min(DateTime, fn -> nil end)

    %{
      sha: sha,
      at: rows |> Enum.map(&elem(&1, 1)) |> Enum.min(DateTime, fn -> at end),
      parents: [],
      subject: "",
      lane: lane,
      first_at: nil,
      reverts: nil,
      ticks: ticks,
      rewrites: [],
      scr: [],
      approved: [],
      approved_at: approved_at,
      accepted: Enum.any?(history, &(Metrics.same_sha?(&1.sha, sha) and &1.accepted))
    }
  end

  defp time(text) when is_binary(text) do
    case DateTime.from_iso8601(text) do
      {:ok, at, _} -> at
      _ -> nil
    end
  end

  defp time(_), do: nil
end
