defmodule LagrangeBrowser.ImagePrune do
  @moduledoc """
  Removes the superseded tags of one image repository the platform builds,
  after a new tag has built (`sandbox/FR-256`). A tag a container still uses
  stays; pruning never fails a build.
  """

  require Logger

  @type run :: (String.t(), [String.t()], keyword() -> {String.t(), non_neg_integer()})

  @doc "Removes every other tag of `keep`'s repository, without force. Always `:ok`."
  @spec superseded(String.t(), run()) :: :ok
  def superseded(keep, run \\ &System.cmd/3) do
    repository = keep |> String.replace(~r/:[^:\/]*$/, "")

    case run.("docker", ["image", "ls", repository, "--format", "{{.Repository}}:{{.Tag}}"],
           stderr_to_stdout: true
         ) do
      {listed, 0} ->
        listed
        |> String.split("\n", trim: true)
        |> Enum.map(&String.trim/1)
        |> Enum.filter(&(String.starts_with?(&1, repository <> ":") and &1 != keep))
        |> Enum.reject(&String.ends_with?(&1, ":<none>"))
        |> Enum.each(&remove(&1, run))

      {output, status} ->
        Logger.warning("image prune: could not list #{repository} (#{status}): #{output}")
    end

    :ok
  rescue
    error ->
      Logger.warning("image prune: #{keep}: #{Exception.message(error)}")
      :ok
  end

  defp remove(tag, run) do
    case run.("docker", ["image", "rm", tag], stderr_to_stdout: true) do
      {_output, 0} -> Logger.info("image prune: removed #{tag}")
      {output, _status} -> Logger.info("image prune: kept #{tag}: #{String.trim(output)}")
    end
  end
end
