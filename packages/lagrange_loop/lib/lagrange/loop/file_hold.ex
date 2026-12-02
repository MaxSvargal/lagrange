defmodule Lagrange.Loop.FileHold do
  @moduledoc """
  The hold a change's `.openspec.yaml` places with `hold:`
  (`coding-loop/FR-427`, `coding-loop/FR-428`): the watch mirrors it into a
  `change:` hold `by: "file"` and lifts the mirror once the base no longer
  sets it. A change whose metadata the check rejects (`verification/FR-1271`)
  is held the same way, with one item for the orchestrator. `hold/4` and
  `unhold/3` write and remove the key (`coding-loop/FR-429`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Gatehouse.OpenSpec.Metadata
  alias Lagrange.Loop.{Git, Inbox}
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

  @doc """
  Sets `hold: reason` and `hold_by:` in the metadata of `change` in the
  checkout `root`, in one commit with `Hold-Set-By:` (`coding-loop/FR-429`).
  Options: `:by` (`:person` or `:orchestrator`), `:actor` (default the one
  `GATEHOUSE_ACTOR` names). `{:ok, sha}` or `{:error, reason}`.
  """
  @spec hold(Path.t(), String.t(), String.t(), keyword()) ::
          {:ok, String.t()} | {:error, String.t()}
  def hold(root, change, reason, opts \\ []) do
    by = Keyword.get(opts, :by, :person)

    with :ok <- actor(opts, "holds"),
         {:ok, _base} <- base(root, change) do
      write(root, change, "Hold #{change}", "Hold-Set-By: #{by}", fn text ->
        text |> Metadata.put("hold", reason) |> Metadata.put("hold_by", to_string(by))
      end)
    end
  end

  @doc """
  Removes `hold:` and `hold_by:` from the metadata of `change` in `root`, in
  one commit with `Hold-Lifted-By:`. The orchestrator lifts only a hold whose
  `hold_by` on the base is `orchestrator`. Options as `hold/4`.
  """
  @spec unhold(Path.t(), String.t(), keyword()) :: {:ok, String.t()} | {:error, String.t()}
  def unhold(root, change, opts \\ []) do
    by = Keyword.get(opts, :by, :person)

    with :ok <- actor(opts, "lifts a hold"),
         {:ok, base} <- base(root, change),
         :ok <- liftable(change, base, by) do
      write(root, change, "Lift the hold on #{change}", "Hold-Lifted-By: #{by}", fn text ->
        text
        |> String.split("\n")
        |> Enum.reject(&String.match?(&1, ~r/^hold(_by)?:/))
        |> Enum.join("\n")
      end)
    end
  end

  defp actor(opts, what) do
    actor =
      Keyword.get_lazy(opts, :actor, fn ->
        Gatehouse.Actor.parse(Lagrange.Env.get("GATEHOUSE_ACTOR"))
      end)

    if actor in [:agent, :runner],
      do:
        {:error, "GATEHOUSE_ACTOR is #{actor}: only a person or the orchestrator's chat #{what}"},
      else: :ok
  end

  defp base(root, change) do
    case Git.run(root, ["show", "HEAD:" <> path(change)]) do
      {:ok, text} -> {:ok, Metadata.parse(text)}
      {:error, _} -> {:error, "no open change named #{change}"}
    end
  end

  defp liftable(change, {:ok, meta}, by) do
    hold = Metadata.text(meta, "hold")
    hold_by = Metadata.text(meta, "hold_by") || "person"

    cond do
      hold in [nil, ""] ->
        {:error, "#{change} has no `hold:` on the base"}

      by == :orchestrator and hold_by != "orchestrator" ->
        {:error,
         "#{change} is held by the person (#{hold}); the person lifts it with " <>
           "mix lagrange.loop unhold #{change}"}

      true ->
        :ok
    end
  end

  defp liftable(change, _meta, _by), do: {:error, "the metadata of #{change} does not parse"}

  defp write(root, change, subject, trailer, edit) do
    path = path(change)
    file = Path.join(root, path)
    original = File.read!(file)
    File.write!(file, edit.(original))
    subject = if String.length(subject) <= 72, do: subject, else: String.slice(subject, 0, 72)
    message = "#{subject}\n\nChange: #{change}\n#{trailer}"

    case Git.run(root, ["commit", "-q", "-m", message, "--", path]) do
      {:ok, _} ->
        {:ok, Git.run!(root, ["rev-parse", "HEAD"])}

      {:error, {_, out}} ->
        File.write!(file, original)
        _ = Git.run(root, ["reset", "-q", "--", path])
        {:error, "the commit was refused: " <> String.trim(out)}
    end
  end

  defp path(change), do: Path.join(["openspec", "changes", change, ".openspec.yaml"])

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
