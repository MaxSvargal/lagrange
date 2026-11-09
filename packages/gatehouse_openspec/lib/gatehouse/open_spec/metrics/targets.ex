defmodule Gatehouse.OpenSpec.Metrics.Targets do
  @moduledoc """
  The ratcheted targets of the weekly report (`verification/FR-1134`,
  design D6): the file the `openspec:` section's `metrics_targets` names,
  one row per metric with its
  direction (`lower` or `higher` is better), target and owner. `tighten/2`
  only moves a target to the four weeks' worst value when that is
  stricter; `loosen/4` loosens one only for a named change.
  """
  @moduledoc tier: :internal

  @header "# Weekly report targets (verification/FR-1134): metric, direction, target, owner.\n" <>
            "# `mix gatehouse.metrics --write` tightens; `--raise METRIC VALUE --change NAME` loosens.\n"

  @type target :: %{direction: String.t(), target: float() | nil, owner: String.t()}
  @type t :: [{String.t(), target()}]

  @doc "The targets file under `root`, as its `openspec:` section names it."
  @spec path(Path.t()) :: Path.t()
  def path(root), do: Path.join(root, Gatehouse.OpenSpec.settings(root)[:metrics_targets])

  @doc "The rows of the file at `path`, in file order; none when it is missing."
  @spec read(Path.t()) :: t()
  def read(path) do
    case File.read(path) do
      {:ok, text} ->
        for line <- String.split(text, "\n", trim: true),
            not String.starts_with?(line, "#"),
            [metric, direction, target | rest] <- [String.split(line, "\t")],
            do:
              {metric,
               %{direction: direction, target: number(target), owner: Enum.join(rest, " ")}}

      {:error, _} ->
        []
    end
  end

  @doc "Writes `targets` to `path` with the header."
  @spec write(Path.t(), t()) :: :ok
  def write(path, targets) do
    rows =
      for {metric, t} <- targets,
          do: Enum.join([metric, t.direction, text(t.target), t.owner], "\t") <> "\n"

    File.mkdir_p!(Path.dirname(path))
    File.write!(path, [@header | rows])
  end

  @doc "`:ok`, `:missed`, or `:none` when either the value or the target is unknown."
  @spec check(target() | nil, number() | nil) :: :ok | :missed | :none
  def check(%{target: target, direction: direction}, value)
      when is_number(target) and is_number(value),
      do: if(better_or_equal?(direction, value, target), do: :ok, else: :missed)

  def check(_target, _value), do: :none

  @doc """
  Moves each target to the worst of `weeks` (a list of metric-to-value
  maps) when every week has a value and the worst is stricter; returns
  the targets and the metrics that moved.
  """
  @spec tighten(t(), [%{String.t() => number() | nil}]) :: {t(), [String.t()]}
  def tighten(targets, weeks) do
    Enum.map_reduce(targets, [], fn {metric, t}, moved ->
      values = Enum.map(weeks, & &1[metric])

      with true <- weeks != [] and Enum.all?(values, &is_number/1),
           worst = worst(t.direction, values),
           true <- t.target == nil or stricter?(t.direction, worst, t.target) do
        {{metric, %{t | target: worst / 1}}, moved ++ [metric]}
      else
        _ -> {{metric, t}, moved}
      end
    end)
  end

  @doc "Sets `metric`'s target to `value` for `change`; `{:error, line}` without a change."
  @spec loosen(t(), String.t(), String.t(), String.t() | nil) :: {:ok, t()} | {:error, String.t()}
  def loosen(_targets, metric, _value, change) when change in [nil, ""],
    do: {:error, "metrics: --raise #{metric} needs --change NAME, the change that loosens it"}

  def loosen(targets, metric, value, change) do
    case {number(value), List.keyfind(targets, metric, 0)} do
      {nil, _} ->
        {:error, "metrics: --raise #{metric}: #{value} is not a number"}

      {_, nil} ->
        {:error, "metrics: --raise #{metric}: no such row in the targets file"}

      {n, {^metric, t}} ->
        {:ok, List.keyreplace(targets, metric, 0, {metric, %{t | target: n, owner: change}})}
    end
  end

  @doc "A target as the file and the report print it: `55`, `1.5`, or `-`."
  @spec text(number() | nil) :: String.t()
  def text(nil), do: "-"
  def text(n) when n == trunc(n), do: Integer.to_string(trunc(n))
  def text(n), do: :erlang.float_to_binary(n / 1, [:short])

  defp number(text) do
    case Float.parse(String.trim(text)) do
      {n, ""} -> n
      _ -> nil
    end
  end

  defp worst("higher", values), do: Enum.min(values)
  defp worst(_lower, values), do: Enum.max(values)

  defp stricter?("higher", value, target), do: value > target
  defp stricter?(_lower, value, target), do: value < target

  defp better_or_equal?("higher", value, target), do: value >= target
  defp better_or_equal?(_lower, value, target), do: value <= target
end
