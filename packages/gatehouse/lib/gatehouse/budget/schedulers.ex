defmodule Gatehouse.Budget.Schedulers do
  @moduledoc """
  The scheduler share of a child VM (`testing/FR-1284`): how many schedulers
  a seat's VM runs on, the setting that turns the bound off, and the merge
  with the `ERL_AFLAGS` an operator already set. `Gatehouse.Budget` and the
  loop call it, so the gate VM, its children and the coder's VMs cannot drift.
  """
  @moduledoc tier: :internal

  @min 2
  @quiet "+sbwt none +sbwtdcpu none +sbwtdio none"

  @started {__MODULE__, :started_aflags}

  @doc """
  The `ERL_AFLAGS` this VM started with: read from `env` at the first call
  and kept, so a `+S` an earlier call wrote is not taken for an operator's.
  """
  @spec started(map()) :: String.t()
  def started(env) do
    case :persistent_term.get(@started, :none) do
      :none ->
        flags = Map.get(env, "ERL_AFLAGS", "")
        :persistent_term.put(@started, flags)
        flags

      flags ->
        flags
    end
  end

  @doc "The words of `Gatehouse.Budget.vm_flags/1`."
  @spec flags(keyword()) :: String.t()
  def flags(opts \\ []), do: String.trim("#{schedulers(opts) || ""} #{@quiet}")

  # The `+S N:N` word of `opts`, nil when the setting is `:off`.
  defp schedulers(opts) do
    case Keyword.get(opts, :setting, :share) do
      :off ->
        nil

      n when is_integer(n) and n > 0 ->
        "+S #{n}:#{n}"

      _share ->
        cpus = Keyword.get_lazy(opts, :cpus, &System.schedulers_online/0)
        n = max(div(div(cpus, max(opts[:seats] || 1, 1)), max(opts[:units] || 1, 1)), @min)
        "+S #{n}:#{n}"
    end
  end

  @doc """
  The setting in force for `current` (an env map): `GATEHOUSE_VM_SCHEDULERS`
  (`off`, `share` or a positive integer), else `opts[:setting]`, else
  `vm_schedulers:` of `.gatehouse.exs`, else `:share`. Any other value fails.
  """
  @spec setting(map(), keyword()) :: :share | :off | pos_integer()
  def setting(current, opts \\ []) do
    case parse(Map.get(current, "GATEHOUSE_VM_SCHEDULERS", "")) do
      nil ->
        value = opts[:setting] || Gatehouse.Config.get(:vm_schedulers, :share)

        parse(value) ||
          raise ArgumentError,
                "vm_schedulers: must be :share, :off or a positive integer, got: " <>
                  inspect(value)

      setting ->
        setting
    end
  end

  defp parse(value) when value in [:share, :off], do: value
  defp parse(value) when is_integer(value) and value > 0, do: value
  defp parse("off"), do: :off
  defp parse("share"), do: :share

  defp parse(value) when is_binary(value) do
    case Integer.parse(value) do
      {n, ""} when n > 0 -> n
      _ -> nil
    end
  end

  defp parse(_value), do: nil

  @doc """
  `current`'s `ERL_AFLAGS` with what a child VM of one seat still needs
  added: `+S N:N` unless it already holds a `+S` (an operator's value stays)
  or the setting is `:off`, and the busy-wait flags unless it holds `+sbwt`.
  `current` also gives `GATEHOUSE_SEATS` and `GATEHOUSE_VM_SCHEDULERS`; `opts`
  are those of `flags/1` (`:units`, `:cpus`, `:setting`).
  """
  @spec merge(map(), keyword()) :: String.t()
  def merge(current, opts \\ []) do
    flags = Map.get(current, "ERL_AFLAGS", "")
    given = Keyword.merge(opts, seats: seats(current), setting: setting(current, opts))

    [
      flags,
      if(String.contains?(flags, "+S "), do: nil, else: schedulers(given)),
      if(String.contains?(flags, "+sbwt "), do: nil, else: @quiet)
    ]
    |> Enum.reject(&(&1 in [nil, ""]))
    |> Enum.join(" ")
  end

  @doc """
  The VMs in `text`, the lines of `ps -axo args=` (`testing/FR-1352`):
  `{n, m}`, the lines whose first word is a `beam.smp` and, of those, the
  ones with no `sbwt none` flag (spelled `+` or `-`).
  """
  @spec census(String.t()) :: {non_neg_integer(), non_neg_integer()}
  def census(text) do
    vms =
      for line <- String.split(text, "\n"),
          [first | _] <- [String.split(line)],
          Path.basename(first) == "beam.smp",
          do: line

    {length(vms), Enum.count(vms, &(not Regex.match?(~r/[+-]sbwt none(\s|$)/, &1)))}
  end

  @doc """
  The status line of the machine's VMs: `vms: <n> running, <m> without
  busy-wait off`, or `vms: unknown <reason>` when the process list cannot be
  read. The command is `ps -axo args=` unless the `:ps_command` seam of
  `Gatehouse.Config.override/1` or the `:ps_command` application env holds
  `{executable, args}`.
  """
  @spec census_line() :: String.t()
  def census_line do
    {command, args} =
      Gatehouse.Config.override(:ps_command) ||
        Application.get_env(:gatehouse, :ps_command, {"ps", ["-axo", "args="]})

    with path when is_binary(path) <- System.find_executable(command),
         {out, 0} <- System.cmd(path, args, stderr_to_stdout: true) do
      {n, m} = census(out)
      "vms: #{n} running, #{m} without busy-wait off"
    else
      nil -> "vms: unknown, no #{command} on the path"
      {_out, status} -> "vms: unknown, the process list command exited #{status}"
    end
  end

  @doc """
  The seats a run's cores are shared over (`testing/FR-1478`): `GATEHOUSE_SEATS`,
  else `GATEHOUSE_BUDGET_CORES` over `GATEHOUSE_RUN_WEIGHT` (rounded down, at
  least 1), else `GATEHOUSE_HEAVY_RUNS` when above 1, else 1.
  """
  @spec seats(map()) :: pos_integer()
  def seats(current) do
    with nil <- positive(current, "GATEHOUSE_SEATS"),
         nil <- budget_seats(current),
         nil <- positive(current, "GATEHOUSE_HEAVY_RUNS") do
      1
    end
  end

  defp budget_seats(current) do
    with cores when is_integer(cores) <- positive(current, "GATEHOUSE_BUDGET_CORES"),
         weight when is_integer(weight) <- positive(current, "GATEHOUSE_RUN_WEIGHT") do
      max(div(cores, weight), 1)
    end
  end

  defp positive(current, key) do
    case Integer.parse(Map.get(current, key, "")) do
      {n, ""} when n > 0 -> n
      _ -> nil
    end
  end
end
