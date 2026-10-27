defmodule LagrangeAdminWeb.AgentsLive.SettingsForm do
  @moduledoc """
  A profile layer's `settings` as the publish form edits them, and back
  (`LagrangeAdminWeb.AgentProfileLive`).

  A blank field is not set, so the layer inherits it. Lists are typed
  comma-separated: a ladder as `medium, high:reasoning` (effort, then the
  rung's tier after a colon), tools as `Read, Grep`, with `none` for an
  empty list and `default` for every built-in tool. `escalation` and
  `prompt` are edited as one JSON object, `other`.

  Nothing here judges a value: `Lagrange.Engine.Profiles.Changes.Validate`
  refuses on publish and names why, and the form shows that.
  """
  @moduledoc tier: :internal

  @named ~w(tier fallback_tier ladder max_turns tools platform_tools web_fetch)

  @doc "The form's fields, filled from a layer's settings."
  @spec from_settings(map()) :: %{String.t() => String.t()}
  def from_settings(settings) when is_map(settings) do
    other = Map.drop(settings, @named)

    %{
      "tier" => to_string(settings["tier"] || ""),
      "fallback_tier" => to_string(settings["fallback_tier"] || ""),
      "web_fetch" => to_string(settings["web_fetch"] || ""),
      "max_turns" => to_string(settings["max_turns"] || ""),
      "ladder" => ladder_text(settings["ladder"]),
      "tools" => list_text(settings["tools"]),
      "platform_tools" => list_text(settings["platform_tools"]),
      "other" => if(other == %{}, do: "", else: Jason.encode!(other, pretty: true))
    }
  end

  @doc "A layer's settings from the form's fields, or why `other` is not JSON."
  @spec to_settings(map()) :: {:ok, map()} | {:error, String.t()}
  def to_settings(params) when is_map(params) do
    with {:ok, other} <- other(params["other"]) do
      settings =
        other
        |> put("tier", blank(params["tier"]))
        |> put("fallback_tier", blank(params["fallback_tier"]))
        |> put("web_fetch", blank(params["web_fetch"]))
        |> put("max_turns", turns(blank(params["max_turns"])))
        |> put("ladder", ladder(blank(params["ladder"])))
        |> put("tools", list(blank(params["tools"])))
        |> put("platform_tools", list(blank(params["platform_tools"])))

      {:ok, settings}
    end
  end

  defp other(nil), do: {:ok, %{}}

  defp other(text) do
    case String.trim(text) do
      "" ->
        {:ok, %{}}

      json ->
        case Jason.decode(json) do
          {:ok, %{} = map} -> {:ok, map}
          _not_an_object -> {:error, "Other settings must be a JSON object."}
        end
    end
  end

  defp put(settings, _key, nil), do: settings
  defp put(settings, key, value), do: Map.put(settings, key, value)

  defp blank(nil), do: nil

  defp blank(text) do
    case String.trim(text) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  # Not a number is passed on as typed, for the publish to refuse by name.
  defp turns(nil), do: nil

  defp turns(text) do
    case Integer.parse(text) do
      {n, ""} -> n
      _other -> text
    end
  end

  defp ladder(nil), do: nil

  defp ladder(text) do
    for rung <- split(text) do
      case String.split(rung, ":", parts: 2) do
        [effort, tier] -> %{"effort" => String.trim(effort), "tier" => String.trim(tier)}
        [effort] -> %{"effort" => effort}
      end
    end
  end

  defp list(nil), do: nil
  defp list("none"), do: []
  defp list("default"), do: "default"
  defp list(text), do: split(text)

  defp split(text),
    do: text |> String.split(",") |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))

  defp ladder_text(nil), do: ""

  defp ladder_text(rungs) when is_list(rungs) do
    Enum.map_join(rungs, ", ", fn
      %{"effort" => effort, "tier" => tier} when is_binary(tier) -> "#{effort}:#{tier}"
      %{"effort" => effort} -> to_string(effort)
      effort -> to_string(effort)
    end)
  end

  defp ladder_text(other), do: inspect(other)

  defp list_text(nil), do: ""
  defp list_text([]), do: "none"
  defp list_text(list) when is_list(list), do: Enum.join(list, ", ")
  defp list_text(other), do: to_string(other)
end
