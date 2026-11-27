defmodule Gatehouse.BaseRefresh do
  @moduledoc """
  A `prepush` whose base moved while it waited for its seats refreshes inside
  them (`testing/FR-1316`): it runs the command `GATEHOUSE_BASE_REFRESH` names
  in the checkout, then runs the gate again as a child that inherits the
  held seat's token, so the merged tree's own steps and code judge it. A run
  refreshes at most twice; `GATEHOUSE_BASE_REFRESHES` carries the count to
  the child. Without the command a behind base refuses (`testing/FR-1234`).
  """

  alias Gatehouse.Base

  @command_env "GATEHOUSE_BASE_REFRESH"
  @count_env "GATEHOUSE_BASE_REFRESHES"
  @most 2

  @doc "The options of the base check: a refreshed child fetches whatever the last fetch's age."
  @spec mirror_opts() :: keyword()
  def mirror_opts, do: if(count() > 0, do: [fetch_age: nil], else: [])

  @doc """
  Handles a base behind its mirror by `message`: refreshes and returns once
  the child gate passed, exits with the child's code when it did not, and
  refuses before the first step when it cannot refresh.
  """
  @spec behind(Path.t(), String.t(), keyword()) :: :ok | no_return()
  def behind(root, message, opts) do
    case {Gatehouse.Config.env(@command_env) || "", count()} do
      {"", _count} -> refuse!(message)
      {_command, count} when count >= @most -> refuse!(message)
      {command, count} -> refresh(root, command, count, message, opts)
    end
  end

  @doc "Refuses the run before its first step, naming why."
  @spec refuse!(String.t()) :: no_return()
  def refuse!(message) do
    Mix.shell().error("prepush: " <> message)
    Mix.raise("prepush refused before its first step: the base is not the mirror's")
  end

  defp refresh(root, command, count, message, opts) do
    case System.cmd("sh", ["-c", command], cd: root, stderr_to_stdout: true) do
      {out, 0} ->
        IO.write(out)
        refreshed(root, count, opts)

      {out, code} ->
        IO.write(out)
        refuse!("#{message}; the refresh `#{command}` exited #{code}: #{last_line(out)}")
    end
  end

  defp refreshed(root, count, opts) do
    case Base.mirror(root, fetch_age: 0) do
      {:ok, mirror} ->
        commit = if mirror, do: mirror.commit, else: head(root)
        Mix.shell().info("prepush: base moved to #{String.slice(commit, 0, 9)}: refreshed")
        child(root, count + 1, opts)

      {:behind, _local, _up, message} ->
        refuse!(message)

      {:error, message} ->
        refuse!(message)
    end
  end

  defp child(root, count, opts) do
    args = ["gatehouse.run", "prepush" | args(opts)]

    {_out, code} =
      System.cmd(System.find_executable("mix") || "mix", args,
        cd: root,
        env: [{@count_env, Integer.to_string(count)}],
        into: IO.stream(:stdio, :line),
        stderr_to_stdout: true
      )

    if code == 0, do: :ok, else: exit({:shutdown, code})
  end

  defp args(opts) do
    Enum.flat_map([:all, :json], &if(opts[&1], do: ["--#{&1}"], else: [])) ++
      Enum.flat_map([:base, :since], &if(opts[&1], do: ["--#{&1}", opts[&1]], else: []))
  end

  defp head(root) do
    {sha, 0} = System.cmd("git", ["rev-parse", "HEAD"], cd: root)
    String.trim(sha)
  end

  defp last_line(out) do
    out |> String.split("\n", trim: true) |> List.last() || "no output"
  end

  defp count do
    case Integer.parse(Gatehouse.Config.env(@count_env) || "") do
      {count, ""} when count > 0 -> count
      _ -> 0
    end
  end
end
