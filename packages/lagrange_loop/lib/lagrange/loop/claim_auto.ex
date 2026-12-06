defmodule Lagrange.Loop.ClaimAuto do
  @moduledoc """
  `mix lagrange.loop claim --auto` (`coding-loop/FR-612`): claims a change for
  a branch after a commit. It takes a free change, refreshes the branch's own
  claim with the checkout's commit as `head`, and never takes from another
  holder: it records one `claim_conflict` event and one orchestrator item.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Claims, Git, Inbox}
  alias Lagrange.Loop.Store.Event

  @spec run(Path.t(), String.t(), String.t()) :: :taken | :refreshed | :conflict | :error
  def run(root, change, name) do
    commit = Git.commit(root, "HEAD")
    before = Claims.read(root)[change]

    case Claims.claim(root, change, name, named: true, check: false, head: commit) do
      :ok ->
        if own?(before, name), do: :refreshed, else: :taken

      {:taken, holder} ->
        if own?(holder, name), do: :refreshed, else: conflict(root, change, name, holder, commit)

      :error ->
        :error
    end
  end

  defp own?(nil, _name), do: false
  defp own?(holder, name), do: hd(String.split(holder, " on ")) == name

  defp conflict(root, change, name, holder, commit) do
    key = "claim_conflict:#{change}:#{holder}:#{name}"

    unless Inbox.items(root) |> Enum.any?(&(&1.key == key)) do
      Ash.create!(
        Event,
        %{
          repo_root: root,
          change: change,
          kind: "claim_conflict",
          data: %{"holder" => holder, "claimant" => name, "commit" => commit}
        },
        action: :record
      )
    end

    Inbox.open(root, %{
      kind: "question",
      addressee: "orchestrator",
      change: change,
      key: key,
      reason:
        "#{name} committed on #{change} at #{commit}, which #{holder} holds; " <>
          "the claim stays with #{holder}",
      data: %{"holder" => holder, "claimant" => name, "commit" => commit}
    })

    :conflict
  end
end
