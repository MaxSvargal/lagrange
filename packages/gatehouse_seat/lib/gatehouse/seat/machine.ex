defmodule Gatehouse.Seat.Machine do
  @moduledoc "The CPUs and memory of this machine, the seat's capacity when the settings name none."

  @doc "The machine's CPUs this process may run on, not the VM's schedulers."
  @spec cpus() :: pos_integer()
  def cpus do
    Enum.find_value(
      [:logical_processors_available, :logical_processors_online, :logical_processors],
      System.schedulers_online(),
      fn key ->
        case :erlang.system_info(key) do
          count when is_integer(count) and count > 0 -> count
          _ -> nil
        end
      end
    )
  end

  @doc "The machine's total memory in MiB."
  @spec memory_mb() :: pos_integer()
  def memory_mb do
    bytes =
      case :os.type() do
        {:unix, :darwin} ->
          with {out, 0} <- System.cmd("sysctl", ["-n", "hw.memsize"], stderr_to_stdout: true),
               {bytes, _} <- Integer.parse(String.trim(out)),
               do: bytes,
               else: (_ -> nil)

        {:unix, _} ->
          with {:ok, text} <- File.read("/proc/meminfo"),
               [_, kb] <- Regex.run(~r/^MemTotal:\s+(\d+) kB/m, text),
               do: String.to_integer(kb) * 1024,
               else: (_ -> nil)

        _ ->
          nil
      end

    div(bytes || 16 * 1024 * 1024 * 1024, 1024 * 1024)
  end
end
