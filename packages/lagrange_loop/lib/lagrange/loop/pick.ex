defmodule Lagrange.Loop.Pick do
  @moduledoc """
  The provider pick before each turn (`coding-loop/FR-185`, `coding-loop/FR-188`,
  design D4 and D7 of `schedule-coder-turns-across-credentials`), a pure
  function of the providers' rows and the role, so a replay reproduces it.

  A row is a map with `name`, `kind`, and the facts the pick reads:
  `granted` (default true), `refused` (nil or the refused item), `held_until`
  (nil or a `DateTime`), `paused` (nil or its setter), `busy` and `lanes`,
  `share` (the share of the weekly allowance used, nil when uncalibrated),
  `turns` (this week) and `maps_model` (default true).

  Options: `:batch` (the provider of the batch's first turn), `:placement`
  (the `loop: [placement:]` keyword), `:reviewer_apart` (`false`, `:provider`
  or `:kind`), `:coder` (`%{name:, kind:}` of the batch's coder),
  `:loop_full` (the loop's `lanes` are full) and `:now`.
  """
  @moduledoc tier: :internal

  @type row :: %{
          required(:name) => String.t(),
          required(:kind) => atom(),
          optional(atom()) => term()
        }
  @type reason ::
          :not_granted
          | {:refused, String.t()}
          | {:held, DateTime.t()}
          | {:paused, String.t()}
          | :full
          | :placement
          | :model
          | {:reviewer_apart, :provider | :kind}
          | :loop_full

  @doc """
  The provider for a turn of `role`: `{:ok, name}`, or `{:wait, reasons}` with
  one `{name, reason}` per provider, in the rows' order.
  """
  @spec pick([row()], atom(), keyword()) :: {:ok, String.t()} | {:wait, [{String.t(), reason()}]}
  def pick(rows, role, opts \\ []) do
    case batch_row(rows, opts[:batch], opts) do
      nil ->
        case ranked(rows, role, opts) do
          [first | _] -> {:ok, first}
          [] -> {:wait, Enum.map(rows, &{&1.name, reason(&1, role, opts)})}
        end

      kept ->
        kept
    end
  end

  @doc "The candidates' names for a new batch of `role`, best first (design D4, step 3)."
  @spec ranked([row()], atom(), keyword()) :: [String.t()]
  def ranked(rows, role, opts \\ []) do
    rows
    |> Enum.filter(&(reason(&1, role, opts) == nil))
    |> Enum.sort_by(&order(&1, role, opts))
    |> Enum.map(& &1.name)
  end

  # coding-loop/FR-185/S1: a started batch stays on its first turn's
  # provider, which already holds its lane; a hold on it makes the turn wait.
  defp batch_row(_rows, nil, _opts), do: nil

  defp batch_row(rows, name, opts) do
    case Enum.find(rows, &(&1.name == name)) do
      nil ->
        nil

      row ->
        case blocking(row, opts) do
          nil -> {:ok, name}
          reason -> {:wait, [{name, reason}]}
        end
    end
  end

  defp reason(row, role, opts) do
    cond do
      not Map.get(row, :granted, true) -> :not_granted
      r = blocking(row, opts) -> r
      not Map.get(row, :maps_model, true) -> :model
      place_index(row, role, opts[:placement]) == nil -> :placement
      apart = apart(row, role, opts) -> apart
      Map.get(row, :busy, 0) >= Map.get(row, :lanes, 1) -> :full
      opts[:loop_full] -> :loop_full
      true -> nil
    end
  end

  defp blocking(row, opts) do
    held = Map.get(row, :held_until)

    cond do
      is_binary(Map.get(row, :refused)) -> {:refused, row.refused}
      held != nil and not passed?(held, opts[:now]) -> {:held, held}
      is_binary(Map.get(row, :paused)) -> {:paused, row.paused}
      true -> nil
    end
  end

  defp passed?(_held, nil), do: false
  defp passed?(held, now), do: DateTime.compare(held, now) != :gt

  defp apart(row, :reviewer, opts) do
    coder = opts[:coder]

    case {opts[:reviewer_apart], coder} do
      {:provider, %{name: name}} when name == row.name -> {:reviewer_apart, :provider}
      {:kind, %{kind: kind}} when kind == row.kind -> {:reviewer_apart, :kind}
      _ -> nil
    end
  end

  defp apart(_row, _role, _opts), do: nil

  # Placement order, then calibrated before uncalibrated, then the share of
  # the week used (turns this week for the uncalibrated), then the name.
  defp order(row, role, opts) do
    share = Map.get(row, :share)

    {place_index(row, role, opts[:placement]), if(share, do: 0, else: 1),
     share || Map.get(row, :turns, 0), row.name}
  end

  defp place_index(row, role, placement) do
    case placement && placement[role] do
      nil ->
        0

      entry ->
        cond do
          is_list(entry[:providers]) -> Enum.find_index(entry[:providers], &(&1 == row.name))
          is_list(entry[:kinds]) -> Enum.find_index(entry[:kinds], &(&1 == row.kind))
          true -> 0
        end
    end
  end

  @doc """
  What a batch does on a `:quota` refusal (`coding-loop/FR-185/S4`, `S5`):
  `:wait` to resume its session on the same provider when the reset is
  within `switch_after` seconds, else `:switch` to end the batch and start its
  remaining tasks fresh on the next pick.
  """
  @spec on_quota(DateTime.t() | nil, DateTime.t(), non_neg_integer()) :: :wait | :switch
  def on_quota(nil, _now, _switch_after), do: :switch

  def on_quota(reset, now, switch_after),
    do: if(DateTime.diff(reset, now, :second) <= switch_after, do: :wait, else: :switch)

  @doc """
  The run event of one pick (design D4): its inputs (the rows, the role and the
  pick options) and its choice, so `coding-loop/FR-66`'s replay reproduces it
  through `replay/1`. Times are ISO 8601 strings, atoms strings.
  """
  @event_opts [:batch, :placement, :reviewer_apart, :coder, :loop_full, :now]

  @spec event([row()], atom(), keyword(), {:ok, String.t()} | {:wait, list()}) :: map()
  def event(rows, role, opts, result) do
    %{
      "role" => Atom.to_string(role),
      "rows" => Enum.map(rows, &encode/1),
      "opts" =>
        opts
        |> Keyword.take(@event_opts)
        |> Map.new(fn {k, v} -> {Atom.to_string(k), encode(v)} end),
      "choice" =>
        case result do
          {:ok, name} -> name
          {:wait, _} -> nil
        end
    }
  end

  @doc "The pick a recorded `event/4` names, computed again from its inputs."
  @spec replay(map()) :: {:ok, String.t()} | {:wait, list()}
  def replay(%{"role" => role, "rows" => rows, "opts" => opts}) do
    opts =
      for {k, v} <- opts,
          key = String.to_existing_atom(k),
          key in @event_opts,
          do: {key, decode(key, v)}

    pick(Enum.map(rows, &decode_row/1), String.to_existing_atom(role), opts)
  end

  defp encode(%DateTime{} = at), do: DateTime.to_iso8601(at)
  defp encode(%{} = map), do: Map.new(map, fn {k, v} -> {to_string(k), encode(v)} end)
  defp encode(list) when is_list(list), do: Enum.map(list, &encode_pair/1)

  defp encode(atom) when is_atom(atom) and atom not in [nil, true, false],
    do: Atom.to_string(atom)

  defp encode(value), do: value

  defp encode_pair({k, v}) when is_atom(k), do: [Atom.to_string(k), encode(v)]
  defp encode_pair(v), do: encode(v)

  @row_keys ~w(name kind granted refused held_until paused busy lanes share turns maps_model)a

  defp decode_row(row) do
    for key <- @row_keys, Map.has_key?(row, Atom.to_string(key)), into: %{} do
      value = row[Atom.to_string(key)]

      {key,
       case key do
         :kind -> String.to_existing_atom(value)
         :held_until when is_binary(value) -> at(value)
         _ -> value
       end}
    end
  end

  defp decode(:now, v) when is_binary(v), do: at(v)
  defp decode(:reviewer_apart, v) when is_binary(v), do: String.to_existing_atom(v)
  defp decode(:coder, %{} = c), do: %{name: c["name"], kind: String.to_existing_atom(c["kind"])}
  defp decode(:placement, entries) when is_list(entries), do: Enum.map(entries, &decode_place/1)
  defp decode(_key, v), do: v

  defp decode_place([role, entry]),
    do: {String.to_existing_atom(role), Enum.map(entry, &decode_entry/1)}

  defp decode_entry(["kinds", kinds]), do: {:kinds, Enum.map(kinds, &String.to_existing_atom/1)}
  defp decode_entry(["providers", names]), do: {:providers, names}

  defp at(text) do
    {:ok, at, _} = DateTime.from_iso8601(text)
    at
  end

  @doc "A wait reason as `status` shows it."
  @spec shown(reason()) :: String.t()
  def shown(:not_granted), do: "not granted"
  def shown({:refused, item}), do: "refused: #{item}"
  def shown({:held, until}), do: "held until #{Calendar.strftime(until, "%H:%M")}"
  def shown({:paused, by}), do: "paused by #{by}"
  def shown(:full), do: "full"
  def shown(:placement), do: "not allowed by placement"
  def shown(:model), do: "maps no model of the role"
  def shown({:reviewer_apart, setting}), do: "reviewer_apart: #{setting}"
  def shown(:loop_full), do: "the loop's lanes are full"

  @doc """
  The providers a `placement` names that no declared provider carries
  (`coding-loop/FR-188/S5`), and the kinds it names that no kind is.
  """
  @spec unknown(keyword() | nil, [String.t()], [atom()]) :: [String.t()]
  def unknown(nil, _names, _kinds), do: []

  def unknown(placement, names, kinds) do
    for {_role, entry} <- placement,
        unknown <-
          Enum.reject(entry[:providers] || [], &(&1 in names)) ++
            Enum.map(Enum.reject(entry[:kinds] || [], &(&1 in kinds)), &Atom.to_string/1),
        uniq: true,
        do: unknown
  end
end
