defmodule Lagrange.Hosting.Beam.Slice do
  @moduledoc """
  Reads a gateway's sandbox slice: `memory.current` and `memory.max`
  (`deployment/FR-035`). The platform's own host is read from the cgroup
  files; a remote gateway answers its launcher's `sample` verb.

  A slice with no cap (`max`) reports the gateway's `memory_total_mb`.

  `read_peak/2` reads one sandbox scope's `memory.peak` and resets it
  (`sandbox/FR-287`); where the kernel cannot reset it, the scope's
  `memory.current` stands in. `pressure/1` reads the slice's ten-second
  memory stall share (`sandbox/FR-300`).
  """

  require Logger

  alias Lagrange.Hosting.Beam.Remote

  @type reading :: %{current_bytes: non_neg_integer(), cap_bytes: non_neg_integer()}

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

  @doc "The slice's current memory and cap."
  @spec read(struct()) :: {:ok, reading()} | {:error, term()}
  def read(%{launch_target: nil} = gateway) do
    with {:ok, dir} <- local_dir(),
         {:ok, current} <- File.read(Path.join(dir, "memory.current")),
         {:ok, max} <- File.read(Path.join(dir, "memory.max")) do
      parse(current, max, gateway)
    end
  end

  def read(%{launch_target: target} = gateway) do
    with {:ok, output} <- Remote.run(target, ["sample"]),
         [current, max] <- String.split(output) do
      parse(current, max, gateway)
    else
      {:error, _} = error -> error
      other -> {:error, {:unreadable_sample, other}}
    end
  end

  @doc """
  The share of the last ten seconds, in percent, in which some sandbox task
  stalled on memory: `some avg10` of the local slice's `memory.pressure`.
  """
  @spec pressure() :: {:ok, float()} | {:error, term()}
  def pressure do
    with {:ok, dir} <- local_dir(),
         {:ok, text} <- File.read(Path.join(dir, "memory.pressure")),
         [_, avg10] <- Regex.run(~r/^some avg10=([\d.]+)/m, text),
         {share, ""} <- Float.parse(avg10) do
      {:ok, share}
    else
      {:error, _} = error -> error
      _ -> {:error, :unreadable_pressure}
    end
  end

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
  @spec parse(String.t(), String.t(), struct()) :: {:ok, reading()} | {:error, term()}
  def parse(current, max, gateway) do
    with {current, ""} <- Integer.parse(String.trim(current)),
         {:ok, cap} <- cap(String.trim(max), gateway) do
      {:ok, %{current_bytes: current, cap_bytes: cap}}
    else
      _ -> {:error, {:unreadable_sample, current, max}}
    end
  end

  defp cap("max", gateway), do: {:ok, gateway.memory_total_mb * 1024 * 1024}

  defp cap(max, _gateway) do
    case Integer.parse(max) do
      {bytes, ""} -> {:ok, bytes}
      _ -> :error
    end
  end

  defp local_dir do
    pattern =
      Keyword.get(
        Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, []),
        :path,
        "/sys/fs/cgroup/user.slice/user-*.slice/user@*.service/" <> cgroup_path(name())
      )

    case Path.wildcard(pattern) do
      [dir | _] -> {:ok, dir}
      [] -> {:error, {:no_slice, pattern}}
    end
  end
end
