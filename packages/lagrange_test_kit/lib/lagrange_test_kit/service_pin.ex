defmodule LagrangeTestKit.ServicePin do
  @moduledoc """
  The one statement of each service version (`deployment/FR-053`): the
  `services.env` at the root of the tree, read here by the test kit, the
  pin's grader and `mix services.outdated`.
  """
  @moduledoc tier: :internal

  @file_name "services.env"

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

  @doc "The pin found above `dir`, as a map; raises naming the file when there is none."
  @spec read!(Path.t()) :: %{String.t() => String.t()}
  def read!(dir \\ File.cwd!()) do
    case nearest(dir) do
      nil -> raise "no #{@file_name} at or above #{Path.expand(dir)}"
      path -> path |> File.read!() |> parse()
    end
  end
end
