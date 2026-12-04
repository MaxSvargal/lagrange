defmodule Lagrange.Hosting.Beam.WorkspaceReclaim do
  @moduledoc """
  Gives a workspace that a local start handed to its sandbox uid back to the
  platform account before the sandbox starts on a remote gateway, which reaches
  it over NFS as that account (`sandbox/FR-342`), and before a move copies it
  (`sandbox/FR-1561`). Runs the gateway role's root helper through `sudo -n`;
  a host without it, or a refusal, is logged and the start or move goes on.
  """
  @moduledoc tier: :internal

  require Logger

  alias Lagrange.Hosting.Beam.Links

  @helper "/usr/local/sbin/lagrange-workspace-reclaim"

  @spec before_launch(struct()) :: :ok
  def before_launch(%{id: id, workspace_path: path}) when is_binary(path) do
    if helper_present?() and Links.remote?(id), do: run(path)
    :ok
  end

  def before_launch(_sandbox), do: :ok

  @doc "Gives the workspace at `path` back to the platform account when this host has the helper and the path."
  @spec reclaim(String.t()) :: :ok
  def reclaim(path) do
    if helper_present?() and File.dir?(path), do: run(path)
    :ok
  end

  @doc "The command run for `path`."
  @spec command(String.t()) :: {String.t(), [String.t()]}
  def command(path), do: {"sudo", ["-n", helper(), path]}

  defp run(path) do
    {cmd, args} = command(path)

    case System.cmd(cmd, args, stderr_to_stdout: true) do
      {_, 0} ->
        :ok

      {output, status} ->
        Logger.warning(
          "hosting: the workspace #{path} was not given back to the platform account " <>
            "(exit #{status}): #{String.slice(output, 0, 300)}"
        )
    end
  end

  defp helper_present?, do: File.exists?(helper())

  defp helper, do: Application.get_env(:lagrange_hosting, __MODULE__, [])[:helper] || @helper
end
