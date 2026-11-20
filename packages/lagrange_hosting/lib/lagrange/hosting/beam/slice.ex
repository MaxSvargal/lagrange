defmodule Lagrange.Hosting.Beam.Slice do
  @moduledoc """
  Reads a gateway's sandbox slice: `memory.current`, `memory.max` and its
  throttle line `memory.high` (`deployment/FR-035`). The
  platform's own host is read from the cgroup files; a remote gateway answers
  its launcher's `sample` verb, whose third field, when sent, is the
  throttle line.

  A slice with no cap (`max`) reports the gateway's `memory_total_mb`; a
  slice with no throttle line (`max`, or no file) reports `high_bytes: nil`.
  `total_bytes/1` is the room sandboxes are placed in: the throttle line when
  it is below the cap.

  `read_peak/2` reads one sandbox scope's `memory.peak` and resets it
  (`sandbox/FR-287`); where the kernel cannot reset it, the scope's
  `memory.current` stands in. `pressure/0` reads the ten-second memory stall
  share of the slice and of the host (`sandbox/FR-300`).
  """

  require Logger

  alias Lagrange.Hosting.Beam.Remote

  @host_pressure_path "/proc/pressure/memory"

  @type reading :: %{
          current_bytes: non_neg_integer(),
          cap_bytes: non_neg_integer(),
          high_bytes: non_neg_integer() | nil
        }

  @doc false
  @spec name() :: String.t()
  def name do
    :ex_sandbox
    |> Application.get_env(:beam, [])
    |> Keyword.get_lazy(:slice, fn -> "#{Lagrange.Config.product_slug()}-sandbox.slice" end)
  end

  @doc false
  @spec cgroup_path(String.t()) :: Path.t()
  def cgroup_path(slice) do
    parts = slice |> String.trim_trailing(".slice") |> String.split("-")

    1..length(parts)
    |> Enum.map(&((Enum.take(parts, &1) |> Enum.join("-")) <> ".slice"))
    |> Path.join()
  end

  @doc "The slice's current memory, cap and throttle line."
  @spec read(struct()) :: {:ok, reading()} | {:error, term()}
  def read(%{launch_target: nil} = gateway) do
    with {:ok, dir} <- local_dir(),
         {:ok, current} <- File.read(Path.join(dir, "memory.current")),
         {:ok, max} <- File.read(Path.join(dir, "memory.max")) do
      high =
        case File.read(Path.join(dir, "memory.high")) do
          {:ok, high} -> high
          {:error, _} -> "max"
        end

      parse(current, max, high, gateway)
    end
  end

  def read(%{launch_target: target} = gateway) do
    with {:ok, output} <- Remote.run(target, ["sample"]),
         [current, max | high] when length(high) <= 1 <- String.split(output) do
      parse(current, max, List.first(high, "max"), gateway)
    else
      {:error, _} = error -> error
      other -> {:error, {:unreadable_sample, other}}
    end
  end

  @doc """
  The bytes sandboxes are placed in: the throttle line when it is below the
  cap, else the cap.
  """
  @spec total_bytes(reading()) :: non_neg_integer()
  def total_bytes(%{cap_bytes: cap, high_bytes: high}) when is_integer(high), do: min(high, cap)
  def total_bytes(%{cap_bytes: cap}), do: cap

  @doc """
  The larger share of the last ten seconds, in percent, of the local slice's
  `some avg10` (some sandbox task stalled on memory) and the host's
  `full avg10` (every task on the host stalled at once). A sandbox scope at
  its own `memory.high` stalls on its own limit, not for want of room: its
  stall leaves the slice's share, which is then the largest `some avg10` of
  the other scopes, and its `full avg10` is taken off the host's. A file that
  cannot be read counts as no stall.
  """
  @spec pressure() :: {:ok, float()}
  def pressure do
    {slice, own} =
      case local_dir() do
        {:ok, dir} -> slice_pressure(dir)
        {:error, _} -> {0.0, 0.0}
      end

    {:ok, max(slice, max(avg10(host_pressure_path(), "full") - own, 0.0))}
  end

  defp slice_pressure(dir) do
    case Path.wildcard(Path.join(dir, "sandbox-*.scope")) do
      [] ->
        {avg10(Path.join(dir, "memory.pressure"), "some"), 0.0}

      scopes ->
        {throttled, others} = Enum.split_with(scopes, &at_own_high?/1)

        {others
         |> Enum.map(&avg10(Path.join(&1, "memory.pressure"), "some"))
         |> Enum.max(fn -> 0.0 end),
         throttled
         |> Enum.map(&avg10(Path.join(&1, "memory.pressure"), "full"))
         |> Enum.max(fn -> 0.0 end)}
    end
  end

  defp at_own_high?(scope) do
    with {:ok, current} <- read_bytes(Path.join(scope, "memory.current")),
         {:ok, high} <- read_bytes(Path.join(scope, "memory.high")) do
      current * 20 >= high * 19
    else
      _ -> false
    end
  end

  defp avg10(path, line) do
    with {:ok, text} <- File.read(path),
         [_, avg10] <- Regex.run(~r/^#{line} avg10=([\d.]+)/m, text),
         {share, ""} <- Float.parse(avg10) do
      share
    else
      _ -> 0.0
    end
  end

  defp host_pressure_path,
    do: Keyword.get(settings(), :host_pressure_path, @host_pressure_path)

  @doc "The peak memory of `sandbox_id`'s scope since the last reading, in bytes."
  @spec read_peak(struct(), String.t()) :: {:ok, non_neg_integer()} | {:error, term()}
  def read_peak(%{launch_target: nil}, sandbox_id) do
    with {:ok, dir} <- local_dir() do
      scope = Path.join(dir, "sandbox-#{sandbox_id}.scope")

      with :unavailable <- read_and_reset(Path.join(scope, "memory.peak")) do
        read_bytes(Path.join(scope, "memory.current"))
      end
    end
  end

  def read_peak(%{launch_target: target}, sandbox_id) do
    with {:ok, output} <- Remote.run(target, ["sample", sandbox_id]),
         {bytes, ""} <- Integer.parse(String.trim(output)) do
      {:ok, bytes}
    else
      {:error, _} = error -> error
      _ -> {:error, {:unreadable_peak, sandbox_id}}
    end
  end

  defp read_and_reset(path) do
    with {:ok, bytes} <- read_bytes(path) do
      case File.write(path, "0") do
        :ok ->
          {:ok, bytes}

        {:error, _} ->
          log_peaks_unavailable()
          :unavailable
      end
    else
      _ -> :unavailable
    end
  end

  defp log_peaks_unavailable do
    unless :persistent_term.get({__MODULE__, :peaks_unavailable}, false) do
      :persistent_term.put({__MODULE__, :peaks_unavailable}, true)

      # Info: a known kernel capability with a working fallback, not a fault.
      Logger.info(
        "hosting: sandbox scope peaks cannot be reset on this kernel; " <>
          "sampling memory.current instead"
      )
    end
  end

  defp read_bytes(path) do
    with {:ok, text} <- File.read(path),
         {bytes, ""} <- Integer.parse(String.trim(text)) do
      {:ok, bytes}
    else
      {:error, reason} -> {:error, {:unreadable_scope, path, reason}}
      _ -> {:error, {:unreadable_scope, path, :malformed}}
    end
  end

  @doc false
  @spec parse(String.t(), String.t(), String.t(), struct()) ::
          {:ok, reading()} | {:error, term()}
  def parse(current, max, high \\ "max", gateway) do
    with {current, ""} <- Integer.parse(String.trim(current)),
         {:ok, cap} <- cap(String.trim(max), gateway),
         {:ok, high} <- high(String.trim(high)) do
      {:ok, %{current_bytes: current, cap_bytes: cap, high_bytes: high}}
    else
      _ -> {:error, {:unreadable_sample, current, max}}
    end
  end

  defp cap("max", gateway), do: {:ok, gateway.memory_total_mb * 1024 * 1024}
  defp cap(max, _gateway), do: bytes(max)

  defp high("max"), do: {:ok, nil}
  defp high(high), do: bytes(high)

  defp bytes(text) do
    case Integer.parse(text) do
      {bytes, ""} -> {:ok, bytes}
      _ -> :error
    end
  end

  defp settings, do: Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])

  defp local_dir do
    pattern =
      Keyword.get(
        settings(),
        :path,
        "/sys/fs/cgroup/user.slice/user-*.slice/user@*.service/" <> cgroup_path(name())
      )

    case Path.wildcard(pattern) do
      [dir | _] -> {:ok, dir}
      [] -> {:error, {:no_slice, pattern}}
    end
  end
end
