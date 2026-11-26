defmodule LagrangeTestKit.Load do
  @moduledoc """
  The host load a test run waits by (`testing/FR-1484`, `testing/FR-1485`).

  The factor is the host's load per logical CPU at the run's first read,
  the larger of the 1 and 5 minute load averages, never under 1 and never
  over 8; it is read once and kept for the run, so every wait of a run
  is scaled alike. An unreadable load or CPU count is a factor of 1.

  Only waits are scaled: how long a test, a message, a database checkout or
  a query may take before the run calls it hung. A ceiling a requirement
  states (a performance budget, `refute_receive_timeout`, a count) is never
  scaled; it stays the budget it is.
  """
  @moduledoc tier: :public

  @cap 8.0
  @key {__MODULE__, :reading}

  # ExUnit's and DBConnection's own defaults, scaled when the key is absent.
  @exunit_defaults [timeout: 60_000, assert_receive_timeout: 100]
  @repo_defaults [
    timeout: 15_000,
    connect_timeout: 5_000,
    queue_target: 50,
    queue_interval: 1_000,
    ownership_timeout: 120_000
  ]

  @typedoc "A reading: the factor, and the load and CPUs it came from (nil when unread)."
  @type reading :: %{factor: float(), load: float() | nil, cpus: pos_integer() | nil}

  @doc "The run's factor: at least 1.0, at most #{@cap}."
  @spec factor() :: float()
  def factor, do: reading().factor

  @doc false
  # The run's reading, taken once and kept for the run.
  @spec reading() :: reading()
  def reading do
    case :persistent_term.get(@key, nil) do
      nil ->
        reading = measure()
        :persistent_term.put(@key, reading)
        reading

      reading ->
        reading
    end
  end

  @doc false
  # The kit's own tests: keep `reading` as the run's, returning the one it replaces.
  @spec keep(reading()) :: reading()
  def keep(reading) do
    previous = reading()
    :persistent_term.put(@key, reading)
    previous
  end

  @doc false
  # The factor of `load` on `cpus`: `load / cpus`, at least 1.0 and at most
  # the cap; 1.0 when either is not a positive number.
  @spec compute(number() | nil, number() | nil) :: float()
  def compute(load, cpus) when is_number(load) and is_number(cpus) and cpus > 0 and load >= 0,
    do: (load / cpus) |> max(1.0) |> min(@cap) |> Float.round(2)

  def compute(_load, _cpus), do: 1.0

  @doc "`ms` scaled by `factor`, the run's by default (`:infinity` stays)."
  @spec scale(non_neg_integer() | :infinity, float()) :: non_neg_integer() | :infinity
  def scale(ms, factor \\ factor())
  def scale(:infinity, _factor), do: :infinity
  def scale(ms, factor) when is_integer(ms) and ms >= 0, do: round(ms * factor)

  @doc """
  `ExUnit.start/1` options with the waits scaled: `:timeout` (ExUnit's
  default 60 s when absent) and `:assert_receive_timeout` (100 ms when
  absent). Every other key, `:refute_receive_timeout` among them, is kept.
  """
  @spec exunit(keyword(), float()) :: keyword()
  def exunit(opts \\ [], factor \\ factor()), do: scaled(opts, @exunit_defaults, factor)

  @doc """
  Repo options with the waits scaled: `:timeout`, `:connect_timeout`,
  `:queue_target`, `:queue_interval` and `:ownership_timeout`, each from its
  DBConnection or sandbox default when absent. Every other key is kept.
  """
  @spec repo(keyword(), float()) :: keyword()
  def repo(opts \\ [], factor \\ factor()), do: scaled(opts, @repo_defaults, factor)

  @doc "One line for the run's log: the factor and the load it came from."
  @spec line(reading()) :: String.t()
  def line(reading \\ reading()) do
    case reading do
      %{factor: factor, load: nil} ->
        "test waits x#{factor} (no load reading)"

      %{factor: factor, load: load, cpus: cpus} ->
        "test waits x#{factor} (load #{load} on #{cpus} CPUs)"
    end
  end

  # The given keys keep their order; an absent wait is added from its default.
  defp scaled(opts, defaults, factor) do
    given =
      Enum.map(opts, fn {key, value} ->
        if Keyword.has_key?(defaults, key), do: {key, scale(value, factor)}, else: {key, value}
      end)

    added =
      for {key, ms} <- defaults, not Keyword.has_key?(opts, key), do: {key, scale(ms, factor)}

    given ++ added
  end

  @doc false
  # A fresh reading of the host's load and CPUs, not kept.
  @spec measure() :: reading()
  def measure do
    load = load()
    cpus = cpus()
    %{factor: compute(load, cpus), load: load, cpus: cpus}
  end

  # The larger of the 1 and 5 minute averages: `/proc/loadavg` on Linux,
  # `sysctl -n vm.loadavg` on macOS, nil elsewhere or when unreadable.
  defp load do
    text =
      case :os.type() do
        {:unix, :linux} ->
          case File.read("/proc/loadavg") do
            {:ok, text} -> text
            _ -> nil
          end

        {:unix, :darwin} ->
          case System.cmd("sysctl", ~w(-n vm.loadavg), stderr_to_stdout: true) do
            {text, 0} -> text
            _ -> nil
          end

        _ ->
          nil
      end

    parse(text)
  rescue
    _ -> nil
  end

  @doc false
  # The larger of the first two numbers of a load text, nil without two.
  @spec parse(String.t() | nil) :: float() | nil
  def parse(text) when is_binary(text) do
    numbers =
      for word <- String.split(text, ~r/[\s{}]+/, trim: true),
          {value, ""} <- [Float.parse(word)],
          do: value

    case numbers do
      [one, five | _] -> max(one, five)
      _ -> nil
    end
  end

  def parse(_text), do: nil

  # Logical CPUs this VM may run on, whatever `+S` it was started with.
  defp cpus do
    Enum.find_value(
      [:logical_processors_available, :logical_processors_online, :logical_processors],
      fn key ->
        case :erlang.system_info(key) do
          n when is_integer(n) and n > 0 -> n
          _ -> nil
        end
      end
    )
  end
end
