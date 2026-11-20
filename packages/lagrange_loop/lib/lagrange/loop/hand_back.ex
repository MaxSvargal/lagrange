defmodule Lagrange.Loop.Handback do
  @moduledoc """
  The hand-back of `mix lagrange.loop resume --change NAME`
  (`coding-loop/FR-609`): when no loop of NAME is live and its newest code
  loop, refused ones aside, ended `failed` or `stalled`, a `handed_back`
  event with the `--by` goes on that loop. `Lagrange.Loop.Watch` then counts
  the loop as stopped and starts NAME again from its branch, within its
  usual limits, locks, holds and claims. The newest loop decides, so the
  hand-back counts for one start: a loop that ends `failed` or `stalled`
  after it needs another `resume --change`.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Store.{Event, Loop}

  @kind "handed_back"

  @doc """
  Hands `change` of `root` back to the watch for `by`; `{:ok, line}` names
  the loop it handed back, or `{:none, line}` says why there was none: a
  live loop, a newest loop that ended otherwise, or no loop.
  """
  @spec hand_back(Path.t(), String.t(), String.t()) :: {:ok | :none, String.t()}
  def hand_back(root, change, by) do
    loops =
      Loop
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(^change in changes and (is_nil(outcome) or outcome != :refused))
      |> Ash.read!()

    code = Enum.filter(loops, &(&1.kind == "code"))

    cond do
      live = Enum.find(loops, &is_nil(&1.outcome)) ->
        {:none, "handed nothing back: loop #{short(live)} of #{change} is live"}

      code == [] ->
        {:none, "handed nothing back: change #{change} has no code loop"}

      hd(code).outcome not in [:failed, :stalled] ->
        newest = hd(code)

        {:none,
         "handed nothing back: the newest loop #{short(newest)} of #{change} ended #{newest.outcome}"}

      true ->
        newest = hd(code)

        Ash.create!(
          Event,
          %{
            loop_id: newest.id,
            repo_root: root,
            change: change,
            kind: @kind,
            data: %{"by" => by, "outcome" => to_string(newest.outcome)}
          },
          action: :record
        )

        {:ok,
         "handed loop #{short(newest)} of change #{change} back to the watch; " <>
           "it starts again from that loop's branch"}
    end
  end

  @doc "The kind of the event a hand-back records: `handed_back`."
  @spec kind() :: String.t()
  def kind, do: @kind

  defp short(loop), do: String.slice(loop.id, 0, 8)
end
