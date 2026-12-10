defmodule Gatehouse.AliasCheck do
  @moduledoc """
  A gate the trunk pre-push hook reads with `mix gatehouse.passed GATE`
  records its pass (`testing/FR-1286`): when the product defines the gate as
  a mix alias, the alias is a list whose last element is
  `gatehouse.passed.record GATE`. A gate Gatehouse runs itself
  (`gatehouse.run GATE` last, or a `Gatehouse.GateSlot` alias of it) and a
  gate with no alias are out of scope. A record before another step fails:
  the step after it can still fail a tree the record called green.
  """
  @moduledoc tier: :public

  # The gates the trunk pre-push hook reads a recorded pass of: `precommit`, or
  # `prepush`, whose pass also lets a push to main through (`testing/FR-1190`).
  @gates ["precommit", "prepush"]

  @typedoc "How a gate's alias records its pass."
  @type status :: :none | :gatehouse | :recorded | {:missing, String.t()}

  @doc """
  `:ok` when each of `gates` (those the pre-push hook reads) of the project
  `config` (`Mix.Project.config/0`) records its pass, else `{:error, text}`
  with a line for each naming the product, the alias, the gate and the line
  to add.
  """
  @spec run(keyword(), [String.t()]) :: :ok | {:error, String.t()}
  def run(config, gates \\ @gates) do
    findings =
      for gate <- gates,
          {:missing, how} <- [status(config, gate)],
          do: "#{config[:app]}: the `#{gate}` alias of mix.exs #{how}; #{fix(gate)}"

    if findings == [], do: :ok, else: {:error, Enum.join(findings, "\n")}
  end

  @doc "The line that makes `gate`'s alias record its pass."
  @spec fix(String.t()) :: String.t()
  def fix(gate),
    do: "add `\"gatehouse.passed.record #{gate}\"` as the last element of the alias list"

  @doc "How the alias of `gate` in the project `config` records its pass."
  @spec status(keyword(), String.t()) :: status()
  def status(config, gate) do
    config
    |> Keyword.get(:aliases, [])
    |> Enum.find_value(fn {name, steps} -> if Atom.to_string(name) == gate, do: steps end)
    |> judge(gate)
  end

  defp judge(nil, _gate), do: :none

  defp judge(steps, gate) when is_list(steps) do
    last = List.last(steps)

    cond do
      runs?(last, gate) ->
        :gatehouse

      records?(last, gate) ->
        :recorded

      Enum.any?(steps, &records?(&1, gate)) ->
        {:missing, "has a step after `gatehouse.passed.record #{gate}`"}

      true ->
        {:missing, "does not end with `gatehouse.passed.record #{gate}`"}
    end
  end

  defp judge(step, gate) when is_binary(step) do
    if runs?(step, gate), do: :gatehouse, else: {:missing, "is the single task #{inspect(step)}"}
  end

  defp judge(step, gate) when is_function(step) do
    if runs?(step, gate),
      do: :gatehouse,
      else: {:missing, "is a function, which cannot be inspected"}
  end

  defp judge(step, _gate), do: {:missing, "is #{inspect(step)}"}

  defp runs?(step, gate) when is_binary(step), do: words?(step, ["gatehouse.run", gate])
  defp runs?(step, gate) when is_function(step), do: slot?(step, gate)
  defp runs?(_step, _gate), do: false

  defp records?(step, gate) when is_binary(step),
    do: words?(step, ["gatehouse.passed.record", gate])

  defp records?(_step, _gate), do: false

  defp words?(step, words), do: List.starts_with?(String.split(step), words)

  defp slot?(fun, gate) do
    {:module, module} = Function.info(fun, :module)
    {:env, env} = Function.info(fun, :env)
    module == Gatehouse.GateSlot and Enum.any?(env, &(is_binary(&1) and runs?(&1, gate)))
  end
end
