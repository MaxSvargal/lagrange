defmodule Lagrange.Loop.FileHold do
  @moduledoc """
  The hold a change's `.openspec.yaml` places with `hold:`
  (`coding-loop/FR-427`, `coding-loop/FR-428`): the watch mirrors it into a
  `change:` hold `by: "file"` and lifts the mirror once the base no longer
  sets it. A change whose metadata the check rejects (`verification/FR-1271`)
  is held the same way, with one item for the orchestrator. A `hold:` naming
  the lanes that run the change is not mirrored once their branches are on
  the base (`coding-loop/FR-906`). `hold/4` and
  `unhold/3` write and remove the key (`coding-loop/FR-429`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Gatehouse.OpenSpec.Metadata
  alias Lagrange.Loop.{Git, Inbox, Watch}
  alias Lagrange.Loop.Steward.HoldEvents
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
    landed = landed(root, rows, commit)

    wanted =
      for row <- rows,
          not Map.has_key?(landed, row.id),
          reason = reason(row, at),
          into: %{},
          do: {row.id, {row, reason}}

    for {change, {row, reason}} <- wanted, not Map.has_key?(mirrors, change) do
      Ash.create!(
        Hold,
        %{repo_root: root, target: "change:" <> change, reason: reason, by: @by, lifts: @lifts},
        action: :place
      )

      if row[:metadata], do: alert(root, config, change, row.metadata)
    end

    for {change, hold} <- mirrors, not Map.has_key?(wanted, change) do
      by = if e = landed[change], do: "watch: " <> Enum.join(e, " "), else: "file at " <> at
      Ash.update!(hold, %{lifted_by: by}, action: :lift)
      Inbox.close(root, "metadata:" <> change)
    end

    :ok
  end

  # `coding-loop/FR-906`: a `hold:` that says lanes run the change holds it
  # only until every such lane's branch is on `commit`.
  defp landed(root, rows, commit) do
    read = HoldEvents.reader(root, commit)

    for %{hold: hold} = row when is_binary(hold) <- rows,
        events = Enum.map(HoldEvents.branches(hold), &("on-base:" <> &1)),
        events != [],
        Enum.all?(events, &match?({:met, _}, read.(&1))),
        into: %{},
        do: {row.id, events}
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
  Sets `hold: reason` and `hold_by:` in the metadata of each of `changes`
  (one name or a list) in the checkout `root`, in one commit with one
  `Change:` trailer per change and `Hold-Set-By:` (`coding-loop/FR-429`,
  `coding-loop/FR-2254`). Every change is checked before any file is
  written: one refusal refuses them all. Options: `:by` (`:person` or
  `:orchestrator`), `:actor` (default the one `GATEHOUSE_ACTOR` names).
  A watch's repository root refuses it (`coding-loop/FR-2768`).
  `{:ok, sha}` or `{:error, reason}`.
  """
  @spec hold(Path.t(), String.t() | [String.t()], String.t(), keyword()) ::
          {:ok, String.t()} | {:error, String.t()}
  def hold(root, changes, reason, opts \\ []) do
    by = Keyword.get(opts, :by, :person)
    changes = List.wrap(changes)

    with :ok <- actor(opts, "holds"),
         :ok <- Watch.commit_refusal(root, "the hold commit"),
         :ok <- each(changes, &with({:ok, _base} <- base(root, &1), do: :ok)) do
      write(root, changes, subject("Hold", changes), "Hold-Set-By: #{by}", fn text ->
        text |> Metadata.put("hold", reason) |> Metadata.put("hold_by", to_string(by))
      end)
    end
  end

  @doc """
  Removes `hold:` and `hold_by:` from the metadata of each of `changes` in
  `root`, in one commit with `Hold-Lifted-By:`. The orchestrator lifts only a
  hold whose `hold_by` on the base is `orchestrator`. Options and the
  all-or-nothing check as `hold/4`.
  """
  @spec unhold(Path.t(), String.t() | [String.t()], keyword()) ::
          {:ok, String.t()} | {:error, String.t()}
  def unhold(root, changes, opts \\ []) do
    by = Keyword.get(opts, :by, :person)
    changes = List.wrap(changes)

    with :ok <- actor(opts, "lifts a hold"),
         :ok <- Watch.commit_refusal(root, "the commit lifting the hold"),
         :ok <- each(changes, &with({:ok, base} <- base(root, &1), do: liftable(&1, base, by))) do
      write(
        root,
        changes,
        subject("Lift the hold on", changes),
        "Hold-Lifted-By: #{by}",
        fn text ->
          text
          |> String.split("\n")
          |> Enum.reject(&String.match?(&1, ~r/^hold(_by|_kind)?:/))
          |> Enum.join("\n")
        end
      )
    end
  end

  # All-or-nothing: every change is checked, and every refusal named, before
  # any file is written.
  defp each([], _check), do: {:error, "no change named"}

  defp each(changes, check) do
    refusals =
      Enum.map(Enum.uniq(changes -- Enum.uniq(changes)), &"#{&1} is named twice") ++
        for change <- Enum.uniq(changes), {:error, reason} <- [check.(change)], do: reason

    if refusals == [], do: :ok, else: {:error, Enum.join(refusals, "\n")}
  end

  defp subject(verb, [change]), do: "#{verb} #{change}"
  defp subject(verb, changes), do: "#{verb} #{length(changes)} changes"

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

  defp write(root, changes, subject, trailer, edit) do
    paths = Enum.map(changes, &path/1)
    originals = for path <- paths, file = Path.join(root, path), do: {file, File.read!(file)}
    for {file, original} <- originals, do: File.write!(file, edit.(original))
    subject = if String.length(subject) <= 72, do: subject, else: String.slice(subject, 0, 72)
    message = "#{subject}\n\n#{Enum.map_join(changes, "\n", &"Change: #{&1}")}\n#{trailer}"

    case Git.run(root, ["commit", "-q", "-m", message, "--" | paths]) do
      {:ok, _} ->
        {:ok, Git.run!(root, ["rev-parse", "HEAD"])}

      {:error, {_, out}} ->
        for {file, original} <- originals, do: File.write!(file, original)
        _ = Git.run(root, ["reset", "-q", "--" | paths])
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
