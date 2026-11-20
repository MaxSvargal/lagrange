defmodule Lagrange.Engine.Profiles.Explain do
  @moduledoc """
  How a resolved value and its source are put in words (`agents/FR-277`,
  `admin-console/FR-024`), the one wording the admin's matrix and
  "explain" and `mix lagrange.config.resolve` share.

  A source is either form: `%Lagrange.Engine.Profiles.Source{}` from a live
  `resolve/2`, or the JSON map a stage's manifest recorded.
  """

  alias Lagrange.Engine.Profiles
  alias Lagrange.Engine.Profiles.Resolved
  alias Lagrange.Engine.Profiles.Source

  # What `lines/1` prints: the launch's value, and the profile field whose
  # source it names (an effort comes from the ladder; a model and provider
  # from the tier's binding).
  @lines [
    {"tier", :tier},
    {"model", :tier},
    {"provider", :tier},
    {"fallback_tier", :fallback_tier},
    {"effort", :ladder},
    {"max_turns", :max_turns},
    {"tools", :tools},
    {"platform_tools", :platform_tools}
  ]

  @doc "One line naming a source, e.g. `tenant layer 7b0e8c56 v2`."
  @spec describe(Source.t() | map() | nil) :: String.t()
  def describe(nil), do: "shipped default"
  def describe(%Source{} = source), do: source |> Map.from_struct() |> json() |> describe()

  def describe(%{} = source) do
    base =
      case source["scope"] do
        scope when scope in [nil, "default"] ->
          "shipped default"

        scope ->
          ["#{scope} layer", short(source["scope_key"]), "v#{source["version"]}"]
          |> Enum.reject(&is_nil/1)
          |> Enum.join(" ")
      end

    case source do
      %{"clamped_from" => from, "cap" => %{} = cap} when not is_nil(from) ->
        "#{base}, clamped from #{from} by the #{cap["plan"]} cap v#{cap["version"]}"

      _unclamped ->
        base
    end
  end

  @doc "A resolved field's value as the screens and the command print it."
  @spec value(term()) :: String.t()
  def value(nil), do: "—"
  def value(:default), do: "every built-in tool"
  def value("default"), do: "every built-in tool"
  def value([]), do: "none"
  def value([%{} | _] = ladder), do: Enum.map_join(ladder, ", ", &rung/1)
  def value(list) when is_list(list), do: Enum.join(list, ", ")
  def value(%Decimal{} = decimal), do: "$" <> Decimal.to_string(decimal, :normal)
  def value(%{} = map) when map == %{}, do: "—"
  def value(%{} = map), do: Enum.map_join(map, ", ", fn {k, v} -> "#{k}: #{v}" end)
  def value(other), do: to_string(other)

  @doc """
  `resolved` as `field  value  source` lines, the launch's values first and
  then the profile's other fields.
  """
  @spec lines(Resolved.t()) :: [String.t()]
  def lines(%Resolved{} = resolved) do
    values = Profiles.values_json(resolved)

    launch =
      for {field, source} <- @lines,
          do: {field, value(values[field]), describe(resolved.provenance[source])}

    rest =
      for field <- [:prompt, :ladder, :escalation, :web_fetch],
          do:
            {Atom.to_string(field), field_value(field, Map.get(resolved.profile, field)),
             describe(resolved.provenance[field])}

    rows = launch ++ rest
    width = rows |> Enum.map(&String.length(elem(&1, 0))) |> Enum.max()
    value_width = rows |> Enum.map(&String.length(elem(&1, 1))) |> Enum.max()

    Enum.map(rows, fn {field, value, source} ->
      "#{String.pad_trailing(field, width)}  #{String.pad_trailing(value, value_width)}  #{source}"
    end)
  end

  defp field_value(:prompt, nil), do: "shipped"
  defp field_value(_field, value), do: value(value)

  defp rung(rung) do
    effort = rung[:effort] || rung["effort"]
    on = rung[:model] || rung["model"] || rung[:tier] || rung["tier"]
    if on, do: "#{effort} on #{on}", else: to_string(effort)
  end

  # A tenant id is long; its first block names it.
  defp short(nil), do: nil

  defp short(key) when is_binary(key) do
    case Ecto.UUID.cast(key) do
      {:ok, _uuid} -> String.slice(key, 0, 8)
      :error -> key
    end
  end

  defp json(map) do
    Map.new(map, fn
      {k, v} when is_atom(v) and not is_nil(v) and not is_boolean(v) ->
        {Atom.to_string(k), Atom.to_string(v)}

      {:cap, %{} = cap} ->
        {"cap", Map.new(cap, fn {k, v} -> {to_string(k), v} end)}

      {k, v} ->
        {Atom.to_string(k), v}
    end)
  end
end
