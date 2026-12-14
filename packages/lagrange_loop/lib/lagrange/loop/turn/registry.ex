defmodule Lagrange.Loop.Turn.Registry do
  @moduledoc """
  The turn kinds of the loop (`coding-loop/FR-2179`): the platform's own and
  the modules a product lists under `loop: [turn_kinds:]`. `check!/1` runs
  when the loop starts: it refuses a listed module that does not implement
  `Lagrange.Loop.Turn` and a `next/2` that names a kind the registry lacks.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Turn

  @kinds [
    Turn.First,
    Turn.Next,
    Turn.Continue,
    Turn.Repair,
    Turn.Restart,
    Turn.Escalate,
    Turn.Blocked,
    Turn.Answer,
    Turn.Rewrite,
    Turn.Merge,
    Turn.Conflict,
    Turn.PlanSplit,
    Turn.Brief,
    Turn.Review,
    Turn.Gate
  ]

  @outcomes [:pass, :findings, :blocked, :overflow, :stop]

  @doc "The platform's kinds."
  @spec builtin() :: [module()]
  def builtin, do: @kinds

  @doc "Every kind under `config`: the platform's, then the product's `turn_kinds:`."
  @spec kinds(keyword()) :: [module()]
  def kinds(config), do: @kinds ++ List.wrap(config[:turn_kinds])

  @doc "The names of every kind under `config`."
  @spec names(keyword()) :: [atom()]
  def names(config), do: Enum.map(kinds(config), & &1.name())

  @doc "The kind named `name` under `config`, or nil."
  @spec fetch(keyword(), atom()) :: module() | nil
  def fetch(config, name), do: Enum.find(kinds(config), &(&1.name() == name))

  @doc """
  The kind that `kind`'s `next/2` names on `outcome` under `config`, or nil
  when it names none: the step `{:turn, KIND}` of `coding-loop/FR-2179`.
  """
  @spec follow(keyword(), module(), Turn.outcome(), map()) :: module() | nil
  def follow(config, kind, outcome, ctx \\ %{}) do
    case kind.next(outcome, ctx) do
      {:turn, name} -> fetch(config, name)
      _ -> nil
    end
  end

  @doc """
  `:ok`, or `{:error, reason}` naming the module and the kind when a listed
  module does not implement the behaviour or a `next/2` names a kind the
  registry lacks.
  """
  @spec check(keyword()) :: :ok | {:error, String.t()}
  def check(config) do
    extra = List.wrap(config[:turn_kinds])

    with :ok <- implemented(extra) do
      names = names(config)
      Enum.find_value(kinds(config), :ok, &unknown_next(&1, names))
    end
  end

  @doc "As `check/1`, raising `ArgumentError` with the reason."
  @spec check!(keyword()) :: :ok
  def check!(config) do
    case check(config) do
      :ok -> :ok
      {:error, reason} -> raise ArgumentError, reason
    end
  end

  defp implemented(modules) do
    case Enum.reject(modules, &(is_atom(&1) and Turn.implements?(&1))) do
      [] ->
        :ok

      [module | _] ->
        {:error,
         "loop: [turn_kinds:] lists #{inspect(module)}, which does not implement Lagrange.Loop.Turn"}
    end
  end

  defp unknown_next(kind, names) do
    Enum.find_value(@outcomes, fn outcome ->
      case kind.next(outcome, %{}) do
        {:turn, name} when is_atom(name) ->
          unless name in names,
            do:
              {:error,
               "the turn kind #{inspect(kind)} names the next kind #{name} on #{outcome}, " <>
                 "which no module of the registry declares"}

        _ ->
          nil
      end
    end)
  end
end
