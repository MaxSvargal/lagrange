defmodule Lagrange.Loop.Steward.Digest do
  @moduledoc """
  The steward's escalations as one inbox item for the person
  (`coding-loop/FR-368`, design D8): keyed `digest:steward:DATE` by the UTC
  day, revised in place with each escalation, each entry with its kind,
  its trigger and the options the steward sees. An entry whose key is
  listed already is not listed twice; a new day's item closes the earlier
  days' ones. An added entry alerts at most once an hour.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Steward.Repository

  @prefix "digest:steward:"
  @alert_every 3600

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

  @doc """
  Lists `entry` in the digest of `root` for the day of `now`: `:added`, or
  `:listed` when it was. An added entry alerts through `notify` (a function
  of the alert; default the inbox's `on_wait` command) unless the digest
  alerted less than an hour before `now`. `name` is the repository whose
  digest it is, by default that of `root`.
  """
  @spec add(Path.t(), DateTime.t(), entry(), (map() -> term()) | nil, String.t() | nil) ::
          :added | :listed
  def add(root, now, entry, notify \\ nil, name \\ nil) do
    name = name || Repository.name(root)
    key = key(now)
    Inbox.close(name, @prefix, [key])
    row = row(entry, now)

    case Enum.find(Inbox.rows(name), &(&1.key == key)) do
      nil ->
        Inbox.open(name, %{
          kind: "steward",
          addressee: "person",
          key: key,
          reason: reason([row]),
          evidence: "mix lagrange.loop inbox",
          data: %{"entries" => [row]}
        })

        alert(root, name, key, now, notify)

      item ->
        entries = item.data["entries"] || []

        if Enum.any?(entries, &(&1["key"] == row["key"])) do
          :listed
        else
          entries = entries ++ [row]
          data = Map.put(item.data, "entries", entries)
          Ash.update!(item, %{reason: reason(entries), data: data}, action: :fold)
          alert(root, name, key, now, notify)
        end
    end
  end

  # D8: one alert an hour at most, its time kept in the digest item.
  defp alert(root, name, key, now, notify) do
    item = Enum.find(Inbox.rows(name), &(&1.key == key))

    last =
      with at when is_binary(at) <- item.data["alerted_at"],
           {:ok, at, _} <- DateTime.from_iso8601(at),
           do: at,
           else: (_ -> nil)

    if last == nil or DateTime.diff(now, last) >= @alert_every do
      (notify || (&Inbox.notify(root, nil, &1))).(%{
        "kind" => "steward",
        "change" => nil,
        "reason" => item.reason,
        "data" => %{"key" => key, "entries" => length(item.data["entries"] || [])}
      })

      data = Map.put(item.data, "alerted_at", DateTime.to_iso8601(now))
      Ash.update!(item, %{reason: item.reason, data: data}, action: :fold)
    end

    :added
  end

  @doc "The entries of the open digest of `root` for the day of `now`, oldest first."
  @spec entries(Path.t(), DateTime.t()) :: [map()]
  def entries(root, now), do: entries_of(Repository.name(root), now)

  @doc "As `entries/2`, of the repository named `name`."
  @spec entries_of(String.t(), DateTime.t()) :: [map()]
  def entries_of(name, now) do
    key = key(now)

    case Enum.find(Inbox.rows(name), &(&1.key == key)) do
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
