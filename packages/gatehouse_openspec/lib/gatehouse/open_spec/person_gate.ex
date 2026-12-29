defmodule Gatehouse.OpenSpec.PersonGate do
  @moduledoc """
  The `person_gated:` and `standing_permissions:` settings as the JSON file
  the plugin's `person-gate.sh` reads, with the hash of the `.gatehouse.exs`
  they came from (`verification/FR-1139`, `verification/FR-1140`).
  """
  @moduledoc tier: :internal

  @doc "Writes the file under `root` and returns its path."
  @spec export(Path.t()) :: Path.t()
  def export(root) do
    settings = Gatehouse.OpenSpec.settings(root)
    source = File.read!(Path.join(root, ".gatehouse.exs"))
    path = Path.join(root, "_build/gatehouse_person_gate.json")
    File.mkdir_p!(Path.dirname(path))

    File.write!(
      path,
      JSON.encode!(%{
        hash: Base.encode16(:crypto.hash(:sha256, source), case: :lower),
        person_gated: settings[:person_gated],
        standing_permissions: settings[:standing_permissions]
      })
    )

    path
  end

  @doc "Raises on an entry of `settings` that is not a word list, or not a permission."
  @spec validate!(keyword()) :: keyword()
  def validate!(settings) do
    for entry <- settings[:person_gated], not words?(entry) do
      raise ArgumentError,
            "openspec: [person_gated:] takes lists of words, " <>
              "as [\"mix\", \"lagrange.loop\", \"accept\"], not #{inspect(entry)}"
    end

    for entry <- settings[:standing_permissions], not permission?(entry) do
      raise ArgumentError,
            "openspec: [standing_permissions:] takes %{id: \"NAME\", command: [\"WORD\", ...], " <>
              "recorded: ~D[YYYY-MM-DD]}, not #{inspect(entry)}"
    end

    settings
  end

  defp permission?(%{id: id, command: command, recorded: %Date{}} = entry),
    do: map_size(entry) == 3 and is_binary(id) and id =~ ~r/\A[\w.-]+\z/ and words?(command)

  defp permission?(_entry), do: false

  defp words?([_ | _] = words), do: Enum.all?(words, &(is_binary(&1) and &1 != ""))
  defp words?(_words), do: false
end
