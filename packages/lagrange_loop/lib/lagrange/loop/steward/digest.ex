defmodule Lagrange.Loop.Steward.Digest do
  @moduledoc """
  The steward's escalations as one inbox item for the person
  (`coding-loop/FR-368`, design D8): keyed `digest:steward:DATE` by the UTC
  day, revised in place with each escalation, each entry with its kind,
  its trigger and the options the steward sees. An entry whose key is
  listed already is not listed twice; a new day's item closes the earlier
  days' ones.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Inbox

  @prefix "digest:steward:"

  @type entry :: %{
          required(:key) => String.t(),
          required(:kind) => String.t(),
          required(:text) => String.t(),
          optional(:trigger) => String.t() | nil,
          optional(:options) => [String.t()]
        }

  @doc "The digest key of the UTC day of `now`."
  @spec key(DateTime.t()) :: String.t()
  def key(now), do: @prefix <> Date.to_iso8601(DateTime.to_date(now))

  @doc "Whether `key` is a steward digest's key."
  @spec key?(term()) :: boolean()
  def key?(key), do: is_binary(key) and String.starts_with?(key, @prefix)

  @doc "Lists `entry` in the digest of `root` for the day of `now`: `:added`, or `:listed` when it was."
  @spec add(Path.t(), DateTime.t(), entry()) :: :added | :listed
  def add(root, now, entry) do
    key = key(now)
    Inbox.close(root, @prefix, [key])
    row = row(entry, now)

    case Enum.find(Inbox.items(root), &(&1.key == key)) do
      nil ->
        Inbox.open(root, %{
          kind: "steward",
          addressee: "person",
          key: key,
          reason: reason([row]),
          evidence: "mix lagrange.loop inbox",
          data: %{"entries" => [row]}
        })

        :added

      item ->
        entries = item.data["entries"] || []

        if Enum.any?(entries, &(&1["key"] == row["key"])) do
          :listed
        else
          entries = entries ++ [row]
          data = Map.put(item.data, "entries", entries)
          Ash.update!(item, %{reason: reason(entries), data: data}, action: :fold)
          :added
        end
    end
  end

  @doc "The entries of the open digest of `root` for the day of `now`, oldest first."
  @spec entries(Path.t(), DateTime.t()) :: [map()]
  def entries(root, now) do
    key = key(now)

    case Enum.find(Inbox.items(root), &(&1.key == key)) do
      nil -> []
      item -> item.data["entries"] || []
    end
  end

  defp row(entry, now) do
    %{
      "key" => entry.key,
      "kind" => entry.kind,
      "text" => entry.text,
      "trigger" => entry[:trigger],
      "options" => entry[:options] || [],
      "at" => DateTime.to_iso8601(now)
    }
  end

  defp reason(entries) do
    lines =
      entries
      |> Enum.with_index(1)
      |> Enum.map_join("; ", fn {e, n} ->
        trigger = if e["trigger"], do: " (trigger #{e["trigger"]})", else: ""

        options =
          if e["options"] != [], do: " options: #{Enum.join(e["options"], " | ")}", else: ""

        "#{n}) #{e["kind"]}: #{e["text"]}#{trigger}#{options}"
      end)

    "the steward escalated #{length(entries)} item(s): " <> lines
  end
end
