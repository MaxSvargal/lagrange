defmodule Gatehouse.OpenSpec.Effect do
  @moduledoc """
  A change's expected effect, the `effect:` key of its `.openspec.yaml`
  (`coding-loop/FR-1625`): `metric`, `op`, `value`, `after` and `source`.
  `parse/2` reads it; `findings/1` reports, naming the change and the key,
  an effect whose `metric` is not the change's `metric:` line, whose `op`,
  `value` or `after` is not of its form or whose `after` is over 48 h, and
  whose `source` names a figure or a command the platform does not
  declare. A `command:` source is declared under the host profile's
  `effect_commands:`.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.{Metadata, Tree}

  @ops ~w(< <= > >=)
  @max_seconds 48 * 3600
  @duration ~r/^\s*(\d+)\s*(m|h)\s*$/

  @vitals ~w(lead_hours landings_per_day near_done near_done_age_days red_main_minutes
             time_to_green_minutes commits_per_hour no_edit_share park_share gate_minutes
             not_green_share flakes overload_reds load_per_core heavy_wait_minutes entries
             cost trend)
  @land_log ~w(train_minutes)

  @type source :: {:vitals | :land_log | :command, String.t()}
  @type t :: %{
          metric: String.t(),
          op: String.t(),
          value: number(),
          after_seconds: pos_integer(),
          source: source()
        }

  @impl true
  def blocking?, do: false

  @impl true
  def findings(root) do
    commands = commands()

    for change <- Tree.load(root, Gatehouse.OpenSpec.settings(root)).changes,
        {:error, problems} <- [parse(change.metadata, commands)],
        problem <- problems,
        do: %Finding{
          rule: "effect",
          file: change.yaml_path,
          message: "#{change.id}: effect #{problem}"
        }
  end

  @doc """
  The `effect:` of a change's metadata: `nil` without one, `{:ok, effect}`,
  or `{:error, problems}` each naming the key. `commands` are the names
  the host profile declares under `effect_commands:`; `:any` takes every
  name.
  """
  @spec parse(Metadata.t(), [String.t()] | :any) :: nil | {:ok, t()} | {:error, [String.t()]}
  def parse(metadata, commands \\ :any) do
    case Map.get(metadata, "effect") do
      nil ->
        nil

      effect when is_map(effect) ->
        line = metadata |> Metadata.text("metric") |> metric_name()
        fields = for {key, value} <- effect, into: %{}, do: {to_string(key), value}

        checks = [
          {:metric, metric(fields["metric"], line)},
          {:op, op(fields["op"])},
          {:value, value(fields["value"])},
          {:after_seconds, after_seconds(fields["after"])},
          {:source, source(fields["source"], commands)}
        ]

        case for({_key, {:error, problem}} <- checks, do: problem) do
          [] -> {:ok, Map.new(checks, fn {key, {:ok, value}} -> {key, value} end)}
          problems -> {:error, problems}
        end

      other ->
        {:error, ["holds #{inspect(other)}, not a mapping of metric, op, value, after, source"]}
    end
  end

  @doc "Whether `read` satisfies the effect's `op value`."
  @spec met?(t(), number()) :: boolean()
  def met?(%{op: "<", value: value}, read), do: read < value
  def met?(%{op: "<=", value: value}, read), do: read <= value
  def met?(%{op: ">", value: value}, read), do: read > value
  def met?(%{op: ">=", value: value}, read), do: read >= value

  @doc "The effect's source as written: `vitals:FIGURE`, `land_log:FIGURE` or `command:NAME`."
  @spec source_text(t()) :: String.t()
  def source_text(%{source: {kind, name}}), do: "#{kind}:#{name}"

  defp metric_name(nil), do: nil
  defp metric_name(line), do: line |> String.split() |> List.first()

  defp metric(metric, line) when is_binary(metric) do
    cond do
      line == nil ->
        {:error, "names `metric: #{metric}`, and the change has no `metric:` line"}

      metric != line ->
        {:error, "names `metric: #{metric}`, while the change's `metric:` line names #{line}"}

      true ->
        {:ok, metric}
    end
  end

  defp metric(other, _line), do: {:error, "has `metric: #{inspect(other)}`, not a name"}

  defp op(op) when op in @ops, do: {:ok, op}
  defp op(other), do: {:error, "has `op: #{inspect(other)}`, not one of <, <=, >, >="}

  defp value(value) when is_number(value), do: {:ok, value}
  defp value(other), do: {:error, "has `value: #{inspect(other)}`, not a number"}

  defp after_seconds(text) when is_binary(text) do
    case Regex.run(@duration, text) do
      [_, n, unit] ->
        seconds = String.to_integer(n) * if(unit == "h", do: 3600, else: 60)

        cond do
          seconds == 0 -> {:error, "has `after: #{text}`, which is no time"}
          seconds > @max_seconds -> {:error, "has `after: #{text}`, over 48h"}
          true -> {:ok, seconds}
        end

      nil ->
        {:error, "has `after: #{text}`, not a duration such as 2h or 90m"}
    end
  end

  defp after_seconds(other),
    do: {:error, "has `after: #{inspect(other)}`, not a duration such as 2h or 90m"}

  defp source(text, commands) when is_binary(text) do
    case String.split(String.trim(text), ":", parts: 2) do
      ["vitals", figure] when figure in @vitals ->
        {:ok, {:vitals, figure}}

      ["land_log", figure] when figure in @land_log ->
        {:ok, {:land_log, figure}}

      ["command", name] when name != "" ->
        if commands == :any or name in commands,
          do: {:ok, {:command, name}},
          else:
            {:error,
             "has `source: #{text}`, a command the host profile's `effect_commands:` does not declare"}

      [kind, figure] when kind in ["vitals", "land_log"] ->
        {:error, "has `source: #{text}`, a figure #{kind} does not declare: #{figure}"}

      _ ->
        {:error, "has `source: #{text}`, not vitals:FIGURE, land_log:FIGURE or command:NAME"}
    end
  end

  defp source(other, _commands),
    do:
      {:error,
       "has `source: #{inspect(other)}`, not vitals:FIGURE, land_log:FIGURE or command:NAME"}

  # The names under `effect_commands:` of the host profile, the file
  # `LAGRANGE_LOOP_HOST` names, else `$XDG_CONFIG_HOME/lagrange/loop_host.exs`
  # (`coding-loop/FR-140`); none without the file.
  @doc false
  @spec commands(%{optional(String.t()) => String.t()}) :: [String.t()]
  def commands(env \\ System.get_env()) do
    path = profile_path(env)

    with true <- File.regular?(path),
         {terms, _} when is_list(terms) <- eval(path),
         true <- Keyword.keyword?(terms),
         commands when is_list(commands) <- Keyword.get(terms, :effect_commands) do
      for {name, _argv} <- commands, do: to_string(name)
    else
      _ -> []
    end
  end

  defp eval(path) do
    Code.eval_file(path)
  rescue
    _ -> nil
  end

  defp profile_path(env) do
    case env["LAGRANGE_LOOP_HOST"] do
      path when is_binary(path) and path != "" ->
        Path.expand(path)

      _ ->
        config =
          env["XDG_CONFIG_HOME"] || Path.join(env["HOME"] || System.user_home!(), ".config")

        Path.join([config, "lagrange", "loop_host.exs"])
    end
  end
end
