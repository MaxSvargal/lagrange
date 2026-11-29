defmodule Gatehouse.HeavyRun.GateHost do
  @moduledoc """
  The agents-only host (`testing/FR-1616`): with `checks: :gate_host` in the
  loop host profile (the file `LAGRANGE_LOOP_HOST` names, else
  `$XDG_CONFIG_HOME/lagrange/loop_host.exs`), or `GATEHOUSE_CHECKS=gate_host`
  over it, every routed check goes to a remote seat while one exists, and
  none runs here. `GATEHOUSE_CHECKS=anywhere` or `checks: :anywhere`, the
  default, keeps the route's own choice.

  `call/3` is the one way such a host asks a seat: a refused or busy seat is
  asked again every 60 s up to 120 min (the lane gate's own
  `LANE_GATE_LOAD_WAIT_S`), a lost connection at most
  twice more, and then the run fails naming the seat.
  """
  @moduledoc tier: :internal

  @every_ms 60_000
  @bound_ms 7_200_000
  @lost_tries 2

  @type answer :: {:ran, term()} | {:refused, String.t()} | {:lost, String.t()}

  @doc "Whether this host sends every check to the gate host."
  @spec on?() :: boolean()
  def on? do
    case Gatehouse.Config.env("GATEHOUSE_CHECKS") do
      "gate_host" -> true
      "anywhere" -> false
      _ -> profile_checks() == :gate_host
    end
  end

  @doc "The profile file the knob is read from."
  @spec profile_path() :: Path.t()
  def profile_path do
    case Gatehouse.Config.env("LAGRANGE_LOOP_HOST") do
      path when is_binary(path) and path != "" ->
        Path.expand(path)

      _ ->
        config =
          Gatehouse.Config.env("XDG_CONFIG_HOME") ||
            Path.join(Gatehouse.Config.env("HOME") || System.user_home!(), ".config")

        Path.join([config, "lagrange", "loop_host.exs"])
    end
  end

  defp profile_checks do
    path = profile_path()

    with true <- File.regular?(path),
         {terms, _} when is_list(terms) <- Code.eval_file(path),
         true <- Keyword.keyword?(terms) do
      terms[:checks]
    else
      _ -> nil
    end
  rescue
    _ -> nil
  end

  @doc """
  Calls `ask` (`-> answer`) for `seat` until it ran: `{:refused, reason}`
  waits and asks again within the bound, `{:lost, reason}` asks again at
  most twice. `{:ran, result}`, or `{:failed, line}` naming the seat.
  `:sleep`, `:every_ms` and `:bound_ms` replace the wait.
  """
  @spec call(map(), (-> answer()), keyword()) :: {:ran, term()} | {:failed, String.t()}
  def call(seat, ask, opts \\ []) do
    sleep = Keyword.get(opts, :sleep, &Process.sleep/1)
    every = Keyword.get(opts, :every_ms, @every_ms)
    bound = Keyword.get(opts, :bound_ms, @bound_ms)
    asked(seat, ask, %{sleep: sleep, every: every, bound: bound, waited: 0, lost: 0})
  end

  defp asked(seat, ask, state) do
    case ask.() do
      {:ran, result} ->
        {:ran, result}

      {:refused, reason} when state.waited + state.every <= state.bound ->
        IO.puts(
          "route: #{seat.name} #{reason}; checks: :gate_host, asking again in " <>
            "#{div(state.every, 1000)} s"
        )

        state.sleep.(state.every)
        asked(seat, ask, %{state | waited: state.waited + state.every})

      {:refused, reason} ->
        {:failed,
         "route: #{seat.name} #{reason}, still after #{div(state.waited, 1000)} s; " <>
           "checks: :gate_host, the run does not run here"}

      {:lost, reason} when state.lost < @lost_tries ->
        IO.puts(
          "route: #{seat.name} #{reason}; checks: :gate_host, retry #{state.lost + 1} of #{@lost_tries}"
        )

        asked(seat, ask, %{state | lost: state.lost + 1})

      {:lost, reason} ->
        {:failed,
         "route: #{seat.name} #{reason}, #{@lost_tries} retries spent; " <>
           "checks: :gate_host, the run does not run here"}
    end
  end
end
