defmodule Gatehouse.Actor do
  @moduledoc """
  Who is committing, from `GATEHOUSE_ACTOR` (`verification/FR-1003`):
  `agent` for an agent session's diff, `runner` for a loop's own commits,
  and a person when it is unset or holds any other value. A diff check
  refuses an agent and reports to anyone else, since a person edits
  contracts, task lists and read-only paths by design.
  """
  @moduledoc tier: :internal

  @type t :: :agent | :runner | :person

  @doc "The actor `GATEHOUSE_ACTOR` names."
  @spec current() :: t()
  def current, do: parse(Gatehouse.Config.env("GATEHOUSE_ACTOR"))

  @doc false
  @spec parse(String.t() | nil) :: t()
  def parse("agent"), do: :agent
  def parse("runner"), do: :runner
  def parse(_other), do: :person

  @doc """
  The module behind `step` whose code calls this module, or `nil`
  (`testing/FR-1343`): its check, or a module its run function calls. A
  step's verdict then depends on `GATEHOUSE_ACTOR`, so it declares `actor:
  true` and its input key holds the actor.
  """
  @spec read_by(Gatehouse.Step.t()) :: module() | nil
  def read_by(%Gatehouse.Step{check: check, run: run}) do
    [check | callees(run)]
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
    |> Enum.find(&(__MODULE__ in referenced(functions(&1))))
  end

  # The modules a run function calls: a capture's own module, or an
  # anonymous function's module and each module its compiled body names.
  defp callees(run) when is_function(run) do
    info = Function.info(run)

    case info[:type] do
      :external -> [info[:module]]
      _local -> [info[:module] | referenced(functions(info[:module], info[:name]))]
    end
  end

  defp callees(_run), do: []

  # The compiled functions of `module` (named `name` when given), as
  # `:beam_disasm` lists them; none when its code cannot be read.
  defp functions(module, name \\ nil) do
    with {:module, _} <- Code.ensure_loaded(module),
         path when is_list(path) <- :code.which(module),
         {:beam_file, _, _, _, _, functions} <- :beam_disasm.file(path) do
      for {:function, fun, _arity, _entry, code} <- functions, name in [nil, fun], do: code
    else
      _ -> []
    end
  end

  # Each module the code calls or captures a function of.
  defp referenced(code), do: code |> refs([]) |> Enum.uniq()

  defp refs({:extfunc, module, _fun, _arity}, acc), do: [module | acc]
  defp refs(fun, acc) when is_function(fun), do: [Function.info(fun, :module) |> elem(1) | acc]
  defp refs(list, acc) when is_list(list), do: Enum.reduce(list, acc, &refs/2)
  defp refs(tuple, acc) when is_tuple(tuple), do: refs(Tuple.to_list(tuple), acc)
  defp refs(_term, acc), do: acc

  @doc """
  A diff check's step outcome: `:ok` with no finding, `{:error, text}` for
  an agent, else the findings printed and `{:warned, text}`.
  """
  @spec outcome(String.t(), [String.t()], t()) ::
          :ok | {:error, String.t()} | {:warned, String.t()}
  def outcome(_name, [], _actor), do: :ok

  def outcome(name, findings, :agent),
    do: {:error, "#{name}:\n" <> Enum.map_join(findings, "\n", &("  " <> &1))}

  def outcome(name, findings, _actor) do
    text = Enum.map_join(findings, "\n", &("  " <> &1))
    Mix.shell().info([:yellow, "#{name}: reported\n", text])
    {:warned, text}
  end
end
