defmodule Lagrange.Loop.Limits do
  @moduledoc """
  The machine's limit of loops at once (`coding-loop/FR-012`), which the
  watch obeys before it starts a loop (`coding-loop/FR-016`). An unset
  limit defaults to the smaller of the cores and the memory runs may hold
  over the profile's `run_memory` (`coding-loop/FR-321`): the `MemoryMax`
  of `lagrange-runs.slice` when the user manager gives one in bytes, else
  the host's memory.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Store.Setting

  @slice "lagrange-runs.slice"
  @run_memory 2 * 1024 * 1024 * 1024

  @doc "The user slice run and gate units live in (`deployment/FR-349`)."
  @spec slice() :: String.t()
  def slice, do: @slice

  @doc "The limit of turns at once, or `nil` when none is set."
  @spec turns() :: pos_integer() | nil
  def turns do
    case Ash.get(Setting, "turns") do
      {:ok, %{value: v}} when is_binary(v) -> String.to_integer(v)
      _ -> nil
    end
  end

  @doc """
  The limit the watch obeys: the one set, else `default/1` with `:cores`
  (default the online schedulers), `:run_memory` and the memory read from
  the run slice through the `systemctl` on `:path`, else `:total` (default
  the host's memory).
  """
  @spec limit(keyword()) :: pos_integer()
  def limit(opts \\ []) do
    turns() ||
      default(
        cores: Keyword.get_lazy(opts, :cores, &System.schedulers_online/0),
        memory: slice_memory(opts[:path]) || Keyword.get_lazy(opts, :total, &total_memory/0),
        run_memory: opts[:run_memory]
      )
  end

  @doc "The smaller of `:cores` and `:memory` over `:run_memory`, at least 1; `:cores` with no memory."
  @spec default(keyword()) :: pos_integer()
  def default(opts) do
    cores = Keyword.fetch!(opts, :cores)

    case opts[:memory] do
      memory when is_integer(memory) ->
        max(min(cores, div(memory, opts[:run_memory] || @run_memory)), 1)

      _ ->
        cores
    end
  end

  defp slice_memory(nil), do: nil

  defp slice_memory(path) do
    with exe when is_list(exe) <- :os.find_executable(~c"systemctl", String.to_charlist(path)),
         {out, 0} <-
           System.cmd(
             List.to_string(exe),
             ["--user", "show", @slice, "-p", "MemoryMax", "--value"],
             stderr_to_stdout: true
           ),
         bytes when is_integer(bytes) <- bytes(out) do
      bytes
    else
      _ -> nil
    end
  end

  defp total_memory do
    with {:ok, info} <- File.read("/proc/meminfo"),
         [_, kb] <- Regex.run(~r/^MemTotal:\s+(\d+) kB$/m, info) do
      String.to_integer(kb) * 1024
    else
      _ ->
        case System.cmd("sysctl", ["-n", "hw.memsize"], stderr_to_stdout: true) do
          {out, 0} -> bytes(out)
          _ -> nil
        end
    end
  rescue
    ErlangError -> nil
  end

  defp bytes(text) do
    case Integer.parse(String.trim(text)) do
      {n, ""} -> n
      _ -> nil
    end
  end

  @doc "Sets the limit of turns at once; `nil` clears it."
  @spec set_turns(pos_integer() | nil) :: :ok
  def set_turns(nil) do
    case Ash.get(Setting, "turns") do
      {:ok, setting} -> Ash.destroy!(setting)
      _ -> :ok
    end

    :ok
  end

  def set_turns(n) when is_integer(n) and n > 0 do
    Ash.create!(Setting, %{key: "turns", value: Integer.to_string(n)}, action: :put)
    :ok
  end
end
