defmodule LagrangeTestKit.ServicePin do
  @moduledoc """
  The one statement of each service version (`deployment/FR-053`): the
  framework's `services.env`, at the root of the checkout this kit comes
  from, with the nearest product `services.env` merged over it as overrides.
  """
  @moduledoc tier: :internal

  @file_name "services.env"
  @framework Path.expand("../../../../services.env", __DIR__)

  @doc "The `KEY=value` lines of a dotenv text, as a map. Comments and blanks are skipped."
  @spec parse(String.t()) :: %{String.t() => String.t()}
  def parse(text) do
    for line <- String.split(text, "\n"),
        [_, key, value] <- [Regex.run(~r/^\s*([A-Z][A-Z0-9_]*)=(.*?)\s*$/, line)],
        into: %{},
        do: {key, value}
  end

  @doc "The nearest `services.env` at or above `dir`, or `nil`."
  @spec nearest(Path.t()) :: Path.t() | nil
  def nearest(dir) do
    dir = Path.expand(dir)
    candidate = Path.join(dir, @file_name)

    cond do
      File.regular?(candidate) -> candidate
      Path.dirname(dir) == dir -> nil
      true -> nearest(Path.dirname(dir))
    end
  end

  @doc "The framework's pin with the nearest `services.env` at or above `dir` merged over it; empty when neither exists."
  @spec read(Path.t(), Path.t() | nil) :: %{String.t() => String.t()}
  def read(dir \\ File.cwd!(), framework \\ framework()) do
    [framework, nearest(dir)]
    |> Enum.filter(&(is_binary(&1) and File.regular?(&1)))
    |> Enum.uniq()
    |> Enum.reduce(%{}, &Map.merge(&2, &1 |> File.read!() |> parse() |> current()))
  end

  @doc "The framework's `services.env`, at the root of the checkout this kit comes from."
  @spec framework() :: Path.t()
  def framework, do: @framework

  defp current(pin) do
    Map.new(pin, fn
      {"AXONN_" <> name = key, value} ->
        if Map.has_key?(pin, "LAGRANGE_" <> name) or frozen?(name),
          do: {key, value},
          else: {"LAGRANGE_" <> name, value}

      entry ->
        entry
    end)
  end

  defp frozen?(name),
    do: String.starts_with?(name, ~w(DB_ AI_ SECRET_KEY_BASE PREVIEW_FRAME_ANCESTORS))

  @doc "`read/1`, raising naming `dir` when no `services.env` exists."
  @spec read!(Path.t()) :: %{String.t() => String.t()}
  def read!(dir \\ File.cwd!()) do
    case read(dir) do
      pin when pin == %{} -> raise "no #{@file_name} at or above #{Path.expand(dir)}"
      pin -> pin
    end
  end
end
