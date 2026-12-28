defmodule Lagrange.Loop.InheritedRed do
  @moduledoc """
  A red gate whose failures the base already has adds no red
  (`coding-loop/FR-10312`): its failures, the failing steps and the failed
  test ids, against the base commit's newest recorded `gate_run` of the gate
  (`coding-loop/FR-10313`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Store.Event

  @test_steps ~r/test|affected|suite|prepush/
  @window_days 14

  @doc """
  The failures of a red: each failed test as `test:FILE:LINE`, and each
  failing step, a test step only when it named no failed test.
  """
  @spec failures([String.t()], [map()]) :: [String.t()]
  def failures(failing, tests) do
    ids = for t <- tests, do: "test:" <> t["test"]
    steps = if ids == [], do: failing, else: Enum.reject(failing, &(&1 =~ @test_steps))
    Enum.sort(Enum.uniq(steps ++ ids))
  end

  @doc """
  The failures of the newest conclusive `gate_run` of `gate` on `tree` in
  `root` over the last #{@window_days} days, or nil when none is recorded: a
  run of another change, or a base run (task `base`) of the change `mine`.
  """
  @spec recorded(Path.t(), String.t(), String.t(), String.t()) :: [String.t()] | nil
  def recorded(root, tree, gate, mine) do
    since = DateTime.add(DateTime.utc_now(), -@window_days * 86_400)

    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(
      kind == "gate_run" and inserted_at >= ^since and data[:tree] == ^tree and
        data[:gate] == ^gate and data[:outcome] not in ["harness", "capped"] and
        (is_nil(change) or change != ^mine or data[:task] == "base")
    )
    |> Ash.Query.sort([seq: :desc], prepend?: true)
    |> Ash.Query.limit(1)
    |> Ash.read!()
    |> case do
      [%{data: d}] -> failures(d["failing"] || [], d["tests"] || [])
      [] -> nil
    end
  end

  @doc "`mine` when it is not empty and the base has each of its failures, else nil."
  @spec shared([String.t()], [String.t()]) :: [String.t()] | nil
  def shared([], _base), do: nil
  def shared(mine, base), do: if(mine -- base == [], do: mine)
end
