defmodule Lagrange.Loop.RehearseOnHost do
  @moduledoc """
  A rehearsal on the loop host (`coding-loop/FR-473`): `mix lagrange.loop
  rehearse CHANGE... --on HOST` pushes the lane branch, and only it, to the
  host's mirror, runs the `loop_host` role file `lagrange-rehearse REPO
  LANE CHANGE...` there over ssh, which rehearses with the loop's signed-in
  CLI and pushes one commit of the records back to the lane, and then
  fast-forwards the checkout's lane to the commit the host names. Main is
  never pushed, and the checkout is not touched until the run has ended.

  HOST is a name, never an address: the remote or the account of the loop
  host `handback:` in `.gatehouse.exs` names (`testing/FR-1211`), so the
  address lives in that one place.
  """
  @moduledoc tier: :internal

  @type host :: %{name: String.t(), ssh: String.t(), remote: String.t(), repo: String.t()}

  # ssh's own exit status when it cannot connect or the connection drops.
  @unreachable 255
  @refused 2
  @not_lanes ~w(main master develop)

  @doc "The loop host `name` names in the `handback:` section of `root`'s `.gatehouse.exs`."
  @spec resolve(Path.t(), String.t()) :: {:ok, host()} | {:error, String.t()}
  def resolve(root, name) do
    section = Gatehouse.Config.section(:handback, root)

    case {section[:host], section[:path]} do
      {ssh, path} when is_binary(ssh) and is_binary(path) ->
        remote = Keyword.get(section, :remote, "server")
        names = Enum.uniq([remote, ssh |> String.split("@") |> hd()])

        if name in names,
          do:
            {:ok,
             %{name: name, ssh: ssh, remote: remote, repo: section[:repo] || Path.basename(path)}},
          else:
            {:error,
             "no loop host is named #{name}: .gatehouse.exs `handback:` names it #{Enum.join(names, " or ")}"}

      _ ->
        {:error,
         "no loop host to rehearse on: .gatehouse.exs has no `handback: [host:, path:]` (testing/FR-1211)"}
    end
  end

  @doc """
  Rehearses `changes` of the lane checked out at `root` on `host`: the
  lane's new head and the host's output, or the exit status and the cause.
  `host_cmd:` replaces `System.cmd/3` for every command, a `(command, args
  -> {output, status})`.
  """
  @spec run(Path.t(), [String.t()], host(), keyword()) ::
          {:ok, String.t(), String.t()} | {:error, non_neg_integer(), String.t()}
  def run(root, changes, host, opts \\ []) do
    cmd = Keyword.get(opts, :host_cmd, &cmd/2)

    with {:ok, lane} <- lane(cmd, root),
         :ok <- push(cmd, root, host, lane),
         {:ok, out} <- rehearse(cmd, host, lane, changes),
         {:ok, head} <- head(out, host),
         :ok <- fast_forward(cmd, root, host, lane, head) do
      {:ok, head, out}
    end
  end

  defp lane(cmd, root) do
    case cmd.("git", ["-C", root, "symbolic-ref", "-q", "--short", "HEAD"]) do
      {name, 0} ->
        name = String.trim(name)

        if name in @not_lanes,
          do:
            {:error, @refused,
             "#{name} is no lane: a rehearsal on the host commits on the lane branch; check the lane out"},
          else: {:ok, name}

      _ ->
        {:error, @refused,
         "the checkout is on no branch: a rehearsal on the host commits on the lane branch; check the lane out"}
    end
  end

  # The lane alone, by its full ref: no other branch or tag leaves the checkout.
  defp push(cmd, root, host, lane) do
    ref = "refs/heads/" <> lane

    case cmd.("git", ["-C", root, "push", "-q", host.remote, "#{ref}:#{ref}"]) do
      {_out, 0} ->
        :ok

      {out, _} ->
        {:error, @refused, "could not push #{lane} to #{host.remote}: #{first_line(out)}"}
    end
  end

  defp rehearse(cmd, host, lane, changes) do
    line = Enum.map_join(["lagrange-rehearse", host.repo, lane | changes], " ", &shell_word/1)

    case cmd.("ssh", ["-o", "BatchMode=yes", host.ssh, line]) do
      {out, 0} ->
        {:ok, out}

      {out, @unreachable} ->
        {:error, @unreachable,
         "lost #{host.name} during the rehearsal: #{first_line(out)}; a started run goes on there, " <>
           "wait for it with: ssh #{host.ssh} lagrange-rehearse --wait #{host.repo} SHORTSHA"}

      {out, status} ->
        {:error, status, out}
    end
  end

  defp head(out, host) do
    case Regex.run(~r/^commit ([0-9a-f]{40})$/m, out) do
      [_, sha] -> {:ok, sha}
      nil -> {:error, 1, "#{host.name} named no commit of the record:\n" <> out}
    end
  end

  defp fast_forward(cmd, root, host, lane, head) do
    with {_, 0} <- cmd.("git", ["-C", root, "fetch", "-q", host.remote, "refs/heads/" <> lane]),
         {_, 0} <- cmd.("git", ["-C", root, "merge", "-q", "--ff-only", head]) do
      :ok
    else
      {out, _} ->
        {:error, 1,
         "the record is #{head} on #{host.remote}/#{lane}, and the lane here did not fast-forward to it " <>
           "(#{first_line(out)}); run: git pull --ff-only #{host.remote} #{lane}"}
    end
  end

  # A word the remote shell reads as itself.
  defp shell_word(word) do
    if word =~ ~r/\A[A-Za-z0-9._\/@:=+-]+\z/,
      do: word,
      else: "'" <> String.replace(word, "'", "'\\''") <> "'"
  end

  defp first_line(out),
    do: out |> String.split("\n", trim: true) |> List.first("no output") |> String.trim()

  defp cmd(command, args) do
    Lagrange.Loop.Spawn.cmd(command, args, stderr_to_stdout: true, deadline: 3_600_000)
  rescue
    error in ErlangError -> {Exception.message(error), @unreachable}
  end
end
