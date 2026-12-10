defmodule LagrangeWeb.Experiments.Config do
  @moduledoc """
  `config :lagrange_web_kit, LagrangeWeb.Experiments`: the product's
  `declarations:` and the deployment's `conclusions:`, set from
  `LAGRANGE_EXPERIMENTS` (`web-shell/FR-1950`, `web-shell/FR-1954`).
  """
  @moduledoc tier: :internal, facade: "LagrangeWeb.Experiments"

  require Logger

  alias LagrangeWeb.Experiments.Declaration

  @doc "Every declared experiment and flag, in configured order."
  @spec declarations() :: [Declaration.t()]
  def declarations, do: Enum.map(get(:declarations, []), & &1.experiment())

  @doc "The boot check: every declaration valid and every key declared once."
  @spec check() :: :ok | {:error, String.t()}
  def check do
    declarations = declarations()

    duplicates =
      declarations
      |> Enum.group_by(& &1.key)
      |> Enum.flat_map(fn
        {_key, [_one]} ->
          []

        {key, [first | others]} ->
          for other <- others,
              do:
                "#{inspect(other.module)}: key #{inspect(key)} is already declared by #{inspect(first.module)}"
      end)

    warn_undeclared_conclusions(declarations)

    case Enum.flat_map(declarations, &faults/1) ++ duplicates do
      [] -> :ok
      faults -> {:error, Enum.join(faults, "; ")}
    end
  end

  @doc "`LAGRANGE_EXPERIMENTS` text, `key=variant` pairs separated by commas, as pairs."
  @spec parse(String.t()) :: [{String.t(), String.t()}]
  def parse(text) do
    for pair <- String.split(text, ",", trim: true),
        [key, variant] <- [pair |> String.split("=", parts: 2) |> Enum.map(&String.trim/1)],
        do: {key, variant}
  end

  @doc "The variant `LAGRANGE_EXPERIMENTS` concludes `declaration` at, or `nil`."
  @spec conclusion(Declaration.t()) :: atom() | nil
  def conclusion(%{key: key, variants: variants}) do
    Enum.find_value(get(:conclusions, []), fn {concluded, variant} ->
      concluded == Atom.to_string(key) &&
        Enum.find(Keyword.keys(variants), &(Atom.to_string(&1) == variant))
    end)
  end

  defp warn_undeclared_conclusions(declarations) do
    declared =
      Map.new(declarations, fn %{key: key, variants: variants} ->
        {Atom.to_string(key), Enum.map(variants, fn {name, _weight} -> Atom.to_string(name) end)}
      end)

    for {key, variant} <- get(:conclusions, []), variant not in Map.get(declared, key, []) do
      Logger.warning(
        "LAGRANGE_EXPERIMENTS: #{key}=#{variant} names no declared experiment and variant; ignored"
      )
    end
  end

  defp faults(%{module: module} = declaration) do
    names = Enum.map(declaration.variants, &elem(&1, 0))
    weights = Enum.map(declaration.variants, &elem(&1, 1))
    integers? = Enum.all?(weights, &(is_integer(&1) and &1 >= 0))

    [
      unless(identifier?(declaration.key),
        do: "key #{inspect(declaration.key)} is not a lowercase identifier"
      ),
      for(
        name <- names,
        not identifier?(name),
        do: "variant #{inspect(name)} is not a lowercase identifier"
      ),
      unless(is_integer(declaration.version) and declaration.version > 0,
        do: "version #{inspect(declaration.version)} is not a positive integer"
      ),
      if(length(names) < 2, do: "declares fewer than two variants"),
      if(length(Enum.uniq(names)) != length(names), do: "declares a variant twice"),
      unless(integers?, do: "weights #{inspect(weights)} are not all non-negative integers"),
      if(integers? and Enum.sum(weights) != 10_000,
        do: "weights sum to #{Enum.sum(weights)}, not 10000"
      ),
      unless(declaration.control in names,
        do: "control #{inspect(declaration.control)} is not one of its variants"
      )
    ]
    |> List.flatten()
    |> Enum.reject(&is_nil/1)
    |> Enum.map(&"#{inspect(module)}: #{&1}")
  end

  defp identifier?(name), do: is_atom(name) and Atom.to_string(name) =~ ~r/^[a-z][a-z0-9_]*$/

  defp get(key, default),
    do:
      Keyword.get(
        Lagrange.Config.get_env(:lagrange_web_kit, LagrangeWeb.Experiments, []),
        key,
        default
      )
end
