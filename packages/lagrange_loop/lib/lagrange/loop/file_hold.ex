defmodule Lagrange.Loop.FileHold do
  @moduledoc """
  The hold a change's `.openspec.yaml` places with `hold:`
  (`coding-loop/FR-427`, `coding-loop/FR-428`): the watch mirrors it into a
  `change:` hold `by: "file"` and lifts the mirror once the base no longer
  sets it. A change whose metadata the check rejects (`verification/FR-1271`)
  is held the same way, with one item for the orchestrator.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.Hold

  @by "file"
  @lifts "commit removing `hold:`"

  @doc """
  Places a mirror for each row of `rows` whose `hold` or `metadata` finding
  is set at `commit` and has none, and lifts each mirror of `root` whose
  change no longer sets either. Returns `:ok`.
  """
  @spec mirror(Path.t(), [map()], String.t(), keyword()) :: :ok
  def mirror(root, rows, commit, config) do
    at = String.slice(commit, 0, 8)
    mirrors = active(root)
    wanted = for row <- rows, reason = reason(row, at), into: %{}, do: {row.id, {row, reason}}

    for {change, {row, reason}} <- wanted, not Map.has_key?(mirrors, change) do
      Ash.create!(
        Hold,
        %{repo_root: root, target: "change:" <> change, reason: reason, by: @by, lifts: @lifts},
        action: :place
      )

      if row[:metadata], do: alert(root, config, change, row.metadata)
    end

    for {change, hold} <- mirrors, not Map.has_key?(wanted, change) do
      Ash.update!(hold, %{lifted_by: "file at " <> at}, action: :lift)
      Inbox.close(root, "metadata:" <> change)
    end

    :ok
  end

  @doc "The active mirrors of `root` by change."
  @spec active(Path.t()) :: %{String.t() => struct()}
  def active(root) do
    Hold
    |> Ash.Query.for_read(:active)
    |> Ash.Query.filter(repo_root == ^root and by == ^@by and like(target, "change:%"))
    |> Ash.read!()
    |> Map.new(fn %{target: "change:" <> change} = hold -> {change, hold} end)
  end

  @doc "The line saying `change` stays held by its file, or `nil` when it is not."
  @spec stays(Path.t(), String.t()) :: String.t() | nil
  def stays(root, change) do
    case active(root)[change] do
      nil -> nil
      hold -> "#{change} stays held by its file: #{hold.reason}; a #{@lifts} lifts it"
    end
  end

  defp reason(%{hold: hold} = row, at) when is_binary(hold) and hold != "",
    do: "#{hold} (file at #{at}, hold_by #{row[:hold_by] || "person"})"

  defp reason(%{metadata: finding}, at) when is_binary(finding),
    do: "the metadata check finds: #{finding} (file at #{at})"

  defp reason(_row, _at), do: nil

  defp alert(root, config, change, finding) do
    Inbox.alert(root, config, %{
      kind: "metadata",
      addressee: "orchestrator",
      change: change,
      reason: "#{change} is held: #{finding}",
      evidence: "mix gatehouse.openspec.check",
      key: "metadata:" <> change
    })
  end
end
