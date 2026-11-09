defmodule Gatehouse.Signal do
  @moduledoc """
  The one way the platform signals a process group.

  `group/2` sends a signal to every process of one group through the
  shell's builtin `kill`, never through a `kill` binary. procps-ng 4.0.4
  (Ubuntu 24.04) turns `/usr/bin/kill -TERM -<pgid>` into `kill(-1, SIGTERM)`,
  which ends every process the user owns: the developer's session, its
  user manager and every other run. The builtin of dash, bash and ash
  sends `kill(-pgid, sig)` as asked.

  A group below 2 is never signalled: `-1` is every process the user owns
  and `0` the caller's own group. Nor is the caller's own group, which
  holds the runner itself and the shell that started it.
  """
  @moduledoc tier: :public

  @signals ~w(TERM KILL INT HUP QUIT USR1 USR2)
  @script ~S(kill -s "$1" -- "-$2")

  @typedoc "A process group id, as an integer or the text a pid file holds."
  @type group :: pos_integer() | String.t()

  @doc """
  Sends `signal` (`"TERM"`, `"KILL"`, `"INT"`, `"HUP"`, `"QUIT"`, `"USR1"`
  or `"USR2"`) to process group `group`. `:refuse` when `group` names no
  group above 1, names the caller's own group, or `signal` is not one of
  those; nothing is signalled then.
  """
  @spec group(group(), String.t()) :: :ok | :refuse | {:error, String.t()}
  def group(group, signal) do
    with {:ok, own} <- own_group(),
         {:ok, {sh, args}} <- command(group, signal, own) do
      case System.cmd(sh, args, stderr_to_stdout: true) do
        {_, 0} -> :ok
        {out, _} -> {:error, out}
      end
    end
  end

  @doc false
  # The command `group/2` runs, `{"/bin/sh", args}`, or `:refuse`, for a
  # caller whose own group is `own`. The group reaches the shell as a
  # positional argument, so no text of it is ever parsed as script.
  @spec command(group(), String.t(), pos_integer()) ::
          {:ok, {String.t(), [String.t()]}} | :refuse
  def command(group, signal, own) when signal in @signals do
    case leader(group) do
      {:ok, ^own} -> :refuse
      {:ok, n} -> {:ok, {"/bin/sh", ["-c", @script, "sh", signal, Integer.to_string(n)]}}
      :refuse -> :refuse
    end
  end

  def command(_group, _signal, _own), do: :refuse

  defp leader(n) when is_integer(n) and n > 1, do: {:ok, n}

  defp leader(text) when is_binary(text) do
    case Integer.parse(String.trim(text)) do
      {n, ""} when n > 1 -> {:ok, n}
      _ -> :refuse
    end
  end

  defp leader(_), do: :refuse

  # Without the caller's own group in hand, nothing is signalled.
  defp own_group do
    with {out, 0} <- System.cmd("ps", ["-o", "pgid=", "-p", System.pid()], stderr_to_stdout: true),
         {n, ""} <- Integer.parse(String.trim(out)) do
      {:ok, n}
    else
      _ -> :refuse
    end
  end
end
