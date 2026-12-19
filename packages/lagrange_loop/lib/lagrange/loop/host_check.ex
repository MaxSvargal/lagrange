defmodule Lagrange.Loop.HostCheck do
  @moduledoc """
  The steward's host check and the host class of a failed loop
  (`coding-loop/FR-718`). Each steward pass records `read/1` on its
  `steward_pass` event; a loop that failed on class `env`, `load` or
  `harness` restarts at the first pass `green/4` reads green: the agent CLI
  answers its version, the check host answers, and the load per core has
  stayed under `load_per_core` for 10 minutes.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Store.Event

  @calm 10 * 60
  @env ~r/not found on PATH|agent CLI \S+ is not on PATH|gives no version/

  @doc """
  The host check of this pass: `"cli"`, whether the agent CLI
  (`opts[:executable]`, default `claude`) answers its version;
  `"check_host"`, whether the check host answers (`opts[:check_host]`, a
  function, else this host); `"load_per_core"`, the one-minute load per core.
  """
  @spec read(keyword()) :: map()
  def read(opts \\ []) do
    reading = Lagrange.Loop.HostProfile.reading()

    %{
      "cli" => cli?(opts[:executable] || "claude", System.get_env("HOME")),
      "check_host" => if(f = opts[:check_host], do: f.() == :ok, else: true),
      "load_per_core" => Float.round(reading.load / reading.cores, 2)
    }
  end

  defp cli?(executable, home) do
    case Lagrange.Loop.Agent.Cli.locate(executable, home) do
      nil ->
        false

      path ->
        match?(
          {_, 0},
          Lagrange.Loop.Spawn.cmd(path, ["--version"], stderr_to_stdout: true, deadline: 10_000)
        )
    end
  rescue
    ErlangError -> false
  end

  @doc """
  The host class of a failed loop from its `events` under the load limit
  `limit`: `"env"` (the agent CLI or a tool missing, a preflight exit 75),
  `"load"` (a load per core over `limit` recorded at the failure),
  `"harness"` (a harness fault), else nil.
  """
  @spec class([struct()], number() | nil) :: String.t() | nil
  def class(events, limit) do
    cond do
      Enum.any?(events, &env?/1) -> "env"
      Enum.any?(events, &hot?(&1.data["load_per_core"], limit)) -> "load"
      Enum.any?(events, &(&1.kind == "harness_fault")) -> "harness"
      true -> nil
    end
  end

  defp env?(%{data: data}) do
    data["exit"] == 75 or
      Enum.any?([data["error"], data["reason"]], &(is_binary(&1) and &1 =~ @env))
  end

  defp hot?(load, limit) when is_number(load) and is_number(limit), do: load >= limit
  defp hot?(_load, _limit), do: false

  @doc "The `steward_pass` events of `root` that carry a host check, oldest first."
  @spec passes(Path.t()) :: [struct()]
  def passes(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == "steward_pass" and not is_nil(data[:host]))
    |> Ash.Query.sort(inserted_at: :asc)
    |> Ash.read!()
  end

  @doc """
  The first of `passes` after `failed_at` and up to `now` whose host check
  is green under `limit`, or nil: the CLI and the check host answer, and
  neither the failure nor a pass read a load per core at or over `limit`
  within the 10 minutes before it.
  """
  @spec green([struct()], DateTime.t(), number() | nil, DateTime.t()) :: struct() | nil
  def green(passes, failed_at, limit, now) do
    passes = Enum.filter(passes, &between?(&1.inserted_at, failed_at, now))

    passes
    |> Enum.reduce_while(failed_at, fn pass, last_hot ->
      host = pass.data["host"]

      cond do
        hot?(host["load_per_core"], limit) ->
          {:cont, pass.inserted_at}

        host["cli"] == true and host["check_host"] == true and
            DateTime.diff(pass.inserted_at, last_hot) >= @calm ->
          {:halt, {:green, pass}}

        true ->
          {:cont, last_hot}
      end
    end)
    |> case do
      {:green, pass} -> pass
      _ -> nil
    end
  end

  defp between?(at, from, to),
    do: DateTime.compare(at, from) == :gt and DateTime.compare(at, to) != :gt
end
