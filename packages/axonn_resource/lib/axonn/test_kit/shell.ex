if Mix.env() == :test do
  defmodule Axonn.TestKit.Shell do
    @moduledoc """
    The Mix shell of a test run (`testing/FR-039`): a test that called
    `capture/0`, and the processes it started, get `Mix.Shell.Process`
    messages; every other test prints through `Mix.Shell.IO`, so
    `capture_io/1` keeps working beside it.
    """

    @behaviour Mix.Shell

    @doc "Sends this test's Mix output to its mailbox as `{:mix_shell, kind, [text]}`."
    @spec capture() :: :ok
    def capture do
      Process.put(__MODULE__, true)
      :ok
    end

    @impl Mix.Shell
    def print_app, do: shell().print_app()

    @impl Mix.Shell
    def info(message), do: shell().info(message)

    @impl Mix.Shell
    def error(message), do: shell().error(message)

    @impl Mix.Shell
    def prompt(message), do: shell().prompt(message)

    @impl Mix.Shell
    def yes?(message, opts \\ []), do: shell().yes?(message, opts)

    @impl Mix.Shell
    def cmd(command, opts \\ []), do: shell().cmd(command, opts)

    defp shell do
      if Enum.any?([self() | Process.get(:"$callers", [])], &captured?/1),
        do: Mix.Shell.Process,
        else: Mix.Shell.IO
    end

    defp captured?(pid) when pid == self(), do: Process.get(__MODULE__, false)

    defp captured?(pid) when is_pid(pid) do
      case Process.info(pid, :dictionary) do
        {:dictionary, dictionary} -> Keyword.get(dictionary, __MODULE__, false)
        nil -> false
      end
    end

    defp captured?(_name), do: false
  end
end
