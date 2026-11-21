defmodule Lagrange.Loop.Decision do
  @moduledoc """
  The data of a ledger `decision` (`coding-loop/FR-229`): `what` and `why`
  of at most 140 characters, `evidence` of at most 5 references, `undo` (a
  command or `none`) and, for a reversal, `reverses`, the key of the
  decision it reverses.
  """
  @moduledoc tier: :internal

  @fields ~w(what why evidence undo)
  @short 140
  @references 5
  @forms "a sha, a ledger key (KIND:KEY), an event id (event:ID) or a repository path with an optional :LINE"

  @doc "`:ok`, or the refusal naming the first field or evidence entry that does not fit."
  @spec validate(map()) :: :ok | {:error, String.t()}
  def validate(data) when is_map(data) do
    with :ok <- present(data),
         :ok <- short(data, "what"),
         :ok <- short(data, "why"),
         :ok <- evidence(data["evidence"]) do
      reverses(data["reverses"])
    end
  end

  def validate(_data),
    do: {:error, "a decision carries a data map with #{Enum.join(@fields, ", ")}"}

  defp present(data) do
    case Enum.find(@fields, &(data[&1] in [nil, "", []])) do
      nil -> :ok
      field -> {:error, "a decision needs #{field}: give --data with #{Enum.join(@fields, ", ")}"}
    end
  end

  defp short(data, field) do
    case data[field] do
      text when is_binary(text) and byte_size(text) > 0 ->
        if String.length(text) <= @short,
          do: :ok,
          else: {:error, "#{field} is #{String.length(text)} characters, over #{@short}"}

      other ->
        {:error, "#{field} is #{inspect(other)}, not a text"}
    end
  end

  defp evidence(list) when is_list(list) and length(list) > @references,
    do: {:error, "evidence holds #{length(list)} references, over #{@references}"}

  defp evidence(list) when is_list(list) do
    case Enum.find(list, &(not reference?(&1))) do
      nil -> :ok
      entry -> {:error, "evidence entry #{inspect(entry)} is not a reference: give #{@forms}"}
    end
  end

  defp evidence(other), do: {:error, "evidence is #{inspect(other)}, not a list of references"}

  defp reverses(nil), do: :ok
  defp reverses(key) when is_binary(key) and key != "", do: :ok
  defp reverses(other), do: {:error, "reverses is #{inspect(other)}, not a decision key"}

  @doc "Whether `entry` is a sha, a ledger key, an event id or a repository path with an optional line."
  @spec reference?(term()) :: boolean()
  def reference?(entry) when is_binary(entry) do
    String.match?(entry, ~r/^[0-9a-f]{7,40}$/) or
      String.match?(entry, ~r/^(lane|merge|decision|plan):\S+$/) or
      String.match?(entry, ~r/^event:[\w-]+$/) or
      (String.match?(entry, ~r/^[\w.\/-]+(:\d+)?$/) and String.contains?(entry, ["/", "."]) and
         not String.starts_with?(entry, "/"))
  end

  def reference?(_entry), do: false

  @doc "The decision's fields as one line part, empty for a decision without data."
  @spec fields(map()) :: String.t()
  def fields(%{"what" => _} = data) do
    reverses = if data["reverses"], do: "; reverses: #{data["reverses"]}", else: ""

    " | what: #{data["what"]}; why: #{data["why"]}; evidence: #{Enum.join(List.wrap(data["evidence"]), ", ")}; undo: #{data["undo"]}" <>
      reverses
  end

  def fields(_data), do: ""

  @doc "The key of each reversed decision in `entries`, mapped to the key of the decision that reversed it."
  @spec reversed_by([struct()]) :: %{String.t() => String.t()}
  def reversed_by(entries) do
    for %{kind: "decision", key: key, data: %{"reverses" => reversed}} <- entries,
        into: %{},
        do: {reversed, key}
  end
end
