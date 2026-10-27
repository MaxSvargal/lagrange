defmodule Lagrange.Passkeys.Aaguids do
  @moduledoc """
  Authenticator names by AAGUID, from the vendored snapshot of the community
  `passkey-authenticator-aaguids` list in `priv/passkeys/aaguids.json`
  (`accounts/FR-029`).
  """
  @moduledoc tier: :internal

  @key {__MODULE__, :names}

  @doc "The authenticator's name for a 16-byte AAGUID, or `nil` when unknown."
  @spec name(binary() | nil) :: String.t() | nil
  def name(<<_::128>> = aaguid), do: Map.get(names(), format(aaguid))
  def name(_aaguid), do: nil

  defp names do
    case :persistent_term.get(@key, nil) do
      nil ->
        names =
          :lagrange_platform
          |> Application.app_dir("priv/passkeys/aaguids.json")
          |> File.read!()
          |> Jason.decode!()

        :persistent_term.put(@key, names)
        names

      names ->
        names
    end
  end

  defp format(<<a::32, b::16, c::16, d::16, e::48>>) do
    [{a, 8}, {b, 4}, {c, 4}, {d, 4}, {e, 12}]
    |> Enum.map_join("-", fn {value, width} ->
      value |> Integer.to_string(16) |> String.downcase() |> String.pad_leading(width, "0")
    end)
  end
end
