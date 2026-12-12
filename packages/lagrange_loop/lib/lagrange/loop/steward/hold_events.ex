defmodule Lagrange.Loop.Steward.HoldEvents do
  @moduledoc """
  The events a hold waits for (`coding-loop/FR-906`): `on-base:REF`,
  `verdict:REF:green|red`, `lane:NAME:done|failed`, `archived:CHANGE` and
  `item:KEY:closed`, and the act after a lift (`requeue BRANCH`, `resume
  TARGET`, `lane_start PLAN`). A hold with no event whose text says a lane
  runs its work ("lane X runs it", "lanes A/B run it") waits for each such
  branch to land, `on-base:lane/X`. `reader/2` reads the events a checkout
  answers alone: `on-base:` and `archived:`.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Git

  @kinds "on-base:REF, verdict:REF:green|red, lane:NAME:done|failed, archived:CHANGE or item:KEY:closed"
  @acts "requeue BRANCH, resume TARGET or lane_start PLAN"
  @name "[A-Za-z0-9][A-Za-z0-9._-]*"

  @doc "`:ok` for an event of the five kinds, else the refusal naming them."
  @spec parse(String.t()) :: :ok | {:error, String.t()}
  def parse(event) do
    ok? =
      case String.split(event, ":") do
        ["on-base", ref] -> ref?(ref)
        ["verdict", ref, status] -> ref?(ref) and status in ["green", "red"]
        ["lane", name, state] -> name?(name) and state in ["done", "failed"]
        ["archived", change] -> name?(change)
        ["item" | key] -> length(key) > 1 and List.last(key) == "closed" and hd(key) != ""
        _ -> false
      end

    if ok?, do: :ok, else: {:error, "the event #{inspect(event)} is not one of #{@kinds}"}
  end

  @doc "`:ok` for an act of the three kinds, else the refusal naming them."
  @spec parse_act(String.t()) :: :ok | {:error, String.t()}
  def parse_act(act) do
    case String.split(act, " ", trim: true) do
      [verb, _arg] when verb in ["requeue", "resume", "lane_start"] -> :ok
      _ -> {:error, "the act #{inspect(act)} is not one of #{@acts}"}
    end
  end

  @doc """
  The lane branches `text` says run the held work, `lane/NAME` each, in
  order: "lane X runs it", "lane X on HOST runs it", "lanes A/B run it",
  "lane/X runs it". None when it names none.
  """
  @spec branches(String.t() | nil) :: [String.t()]
  def branches(nil), do: []

  def branches(text) do
    pattern = ~r/\blanes?(?:\s+|\/)(#{@name}(?:\/#{@name})*)(?:\s+on\s+\S+)?\s+runs?\b/

    for [_, names] <- Regex.scan(pattern, text),
        name <- String.split(names, "/"),
        name != "lane",
        uniq: true,
        do: "lane/" <> name
  end

  @doc """
  The events `hold` waits for: its stored event, else, for a `change:`
  hold, one `on-base:` per lane branch its reason or lift text names
  (`branches/1`).
  """
  @spec of(map()) :: [String.t()]
  def of(%{event: event}) when is_binary(event), do: [event]

  def of(%{target: "change:" <> _} = hold),
    do: Enum.map(branches("#{hold.reason} #{hold.lifts}"), &("on-base:" <> &1))

  def of(_hold), do: []

  @doc """
  A reader of the events `root`'s checkout answers against `base`:
  `{:met, value}`, `{:unmet, value}`, or `:unread` for a kind another
  reads. A branch with no ref left is on the base when a merge on the base
  names it.
  """
  @spec reader(Path.t(), String.t()) :: (String.t() -> {:met | :unmet, String.t()} | :unread)
  def reader(root, base) do
    fn
      "on-base:" <> ref -> on_base(root, base, ref)
      "archived:" <> change -> archived(root, base, change)
      _ -> :unread
    end
  end

  defp on_base(root, base, ref) do
    case tip(root, ref) do
      nil ->
        case merged_by(root, base, ref) do
          nil -> {:unmet, "no ref #{ref}"}
          sha -> {:met, "#{ref} merged by #{sha}"}
        end

      tip ->
        if match?({:ok, _}, Git.run(root, ["merge-base", "--is-ancestor", tip, base])),
          do: {:met, "#{short(tip)} on base"},
          else: {:unmet, "#{short(tip)} not on base"}
    end
  end

  # The ref as named, else a remote's branch of that name.
  defp tip(root, ref) do
    case Git.run(root, ["rev-parse", "-q", "--verify", ref <> "^{commit}"]) do
      {:ok, sha} ->
        String.trim(sha)

      _ ->
        case Git.run(root, ["for-each-ref", "--format=%(objectname)", "refs/remotes/*/" <> ref]) do
          {:ok, out} -> out |> String.split("\n", trim: true) |> List.first()
          _ -> nil
        end
    end
  end

  defp merged_by(root, base, ref) do
    grep = "^Merge (.*[ '/])?#{String.replace(ref, ".", "\\.")}([:' ]|$)"

    case Git.run(root, ["log", base, "--merges", "-1", "--format=%h", "-E", "--grep", grep]) do
      {:ok, sha} when sha != "" -> String.trim(sha)
      _ -> nil
    end
  end

  defp archived(root, base, change) do
    case Git.run(root, ["ls-tree", "--name-only", "#{base}:openspec/changes/archive"]) do
      {:ok, out} ->
        if Enum.any?(
             String.split(out, "\n"),
             &(&1 == change or String.ends_with?(&1, "-" <> change))
           ),
           do: {:met, "archived"},
           else: {:unmet, "not archived"}

      _ ->
        {:unmet, "not archived"}
    end
  end

  defp short(sha), do: String.slice(sha, 0, 8)

  defp ref?(ref), do: ref != "" and String.match?(ref, ~r/^[A-Za-z0-9][A-Za-z0-9._\/-]*$/)
  defp name?(name), do: String.match?(name, ~r/^#{@name}$/)
end
