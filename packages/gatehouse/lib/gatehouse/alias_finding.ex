defmodule Gatehouse.AliasFinding do
  @moduledoc """
  Names a gate alias in the project's `mix.exs` that runs steps and records
  no pass (`testing/FR-1226`): a literal list of steps under the gate's name
  whose last step is not `gatehouse.passed.record GATE` and that holds no
  `gatehouse.run GATE`. An alias built by a call or ending in a function is
  not read.
  """

  @doc "The finding for `gate` in `root/mix.exs`, or `nil` when there is none."
  @spec finding(atom() | String.t(), Path.t()) :: String.t() | nil
  def finding(gate, root) do
    gate = to_string(gate)

    with {:ok, source} <- File.read(Path.join(root, "mix.exs")),
         {:ok, ast} <- quoted(source),
         {line, steps} <- find_alias(ast, gate),
         true <- unrecorded?(steps, gate) do
      "the `#{gate}` alias at mix.exs:#{line} runs its steps and records no pass; " <>
        "append \"#{record_step(gate)}\" as its last step (`Gatehouse.GateAlias.wrap/2` does)"
    else
      _ -> nil
    end
  end

  defp record_step(gate), do: "gatehouse.passed.record #{gate}"

  defp quoted(source) do
    Code.string_to_quoted(source,
      literal_encoder: &{:ok, {:__block__, &2, [&1]}},
      emit_warnings: false
    )
  end

  defp find_alias(ast, gate) do
    {_, found} =
      Macro.prewalk(ast, nil, fn
        {{:__block__, meta, [key]}, {:__block__, _, [steps]}} = node, nil
        when is_atom(key) and is_list(steps) and key != nil ->
          if Atom.to_string(key) == gate,
            do: {node, {meta[:line], Enum.map(steps, &literal/1)}},
            else: {node, nil}

        node, found ->
          {node, found}
      end)

    found
  end

  defp literal({:__block__, _, [value]}) when is_binary(value), do: value
  defp literal(_node), do: :opaque

  defp unrecorded?(steps, gate) do
    last = List.last(steps)

    last != :opaque and last != record_step(gate) and
      not Enum.any?(steps, &runs_gate?(&1, gate))
  end

  defp runs_gate?(step, gate) when is_binary(step) do
    case String.split(step) do
      ["gatehouse.run", ^gate | _] -> true
      _ -> false
    end
  end

  defp runs_gate?(_step, _gate), do: false
end
