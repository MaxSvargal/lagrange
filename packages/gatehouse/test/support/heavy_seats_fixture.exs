defmodule Gatehouse.HeavySeatsFixture do
  @moduledoc false
  # lint.comments:long
  # Two seats in one test (`testing/FR-1347`, `testing/FR-1350`): the local
  # seat `mac`, a queue of `Gatehouse.HeavyQueueFixture` in `DIR/mac`, and the
  # remote seat `dev1`, a second queue in the clone `DIR/dev1` that a stub `ssh` on the
  # local PATH answers from. `ssh HOST lagrange-lane-gate REPO heavy ARGS`
  # runs `mix gatehouse.heavy ARGS` against the remote queue; `ssh HOST
  # lagrange-lane-gate REPO GATE` keeps its stdin in `DIR/received.bundle`, prints the seat line,
  # `remote-out GATE` and the step table's head `GATE:`, and exits with the number in `DIR/remote-exit` (0). A
  # file `DIR/slow` makes every answer wait 30 s; an executable `DIR/remote-hook`
  # runs with the gate before a gate run answers, and a file `DIR/remote-refuse`
  # makes the host refuse it with that text before it starts. A stub `mix` on the PATH
  # starts as a fixture run named `mix ARGS` and exits with `DIR/mix-exit`.
  # Both repositories share a bare `server` remote; the local one is a
  # commit ahead of it. A seat report waits `report_ms:` (20 s, roomy for a
  # loaded host, whose stub boots a VM per answer).

  import Gatehouse.HeavyQueueFixture

  def two_seats(dir, opts \\ []) do
    server = Path.join(dir, "server.git")
    {_, 0} = System.cmd("git", ["init", "-q", "--bare", "-b", "main", server])

    local =
      seat(
        dir,
        "mac",
        "[heavy_run: [docker_free_floor: 0], heavy: [seat: \"mac\", seats: [dev1: [host: \"dev1\", repo: \"dev1\"]]]]"
      )

    remote = seat(dir, "dev1", "[heavy_run: [docker_free_floor: 0], heavy: [seat: \"dev1\"]]")
    remote = %{remote | env: remote.env ++ Keyword.get(opts, :remote_env, [])}

    for repo <- [local.dir, remote.dir] do
      git(repo, ["remote", "add", "server", server])
    end

    git(local.dir, ["commit", "-q", "--allow-empty", "-m", "base"])
    git(local.dir, ["push", "-q", "server", "HEAD:main"])
    git(local.dir, ["commit", "-q", "--allow-empty", "-m", "lane"])
    git(remote.dir, ["fetch", "-q", "server"])
    git(remote.dir, ["checkout", "-q", "-B", "main", "server/main"])

    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    stub(bin, "mix", mix(dir, local))
    stub(bin, "remote-heavy", remote_heavy(remote, bin))
    stub(bin, "ssh", ssh(dir, bin))
    path = {"PATH", bin <> ":" <> System.get_env("PATH", "")}

    %{
      dir: dir,
      bin: bin,
      local: %{
        local
        | env: [
            path,
            {"GATEHOUSE_SEAT_REPORT_MS", Integer.to_string(Keyword.get(opts, :report_ms, 20_000))}
            | local.env
          ]
      },
      remote: %{remote | env: [path | remote.env]}
    }
  end

  defp seat(dir, name, config) do
    seat_dir = Path.join(dir, name)
    File.mkdir_p!(seat_dir)
    context = queue(seat_dir)
    File.write!(Path.join(seat_dir, ".gatehouse.exs"), config <> "\n")
    git(seat_dir, ["config", "user.email", "t@example.com"])
    git(seat_dir, ["config", "user.name", "t"])
    context
  end

  def git(dir, args) do
    {out, 0} = System.cmd("git", ["-C", dir | args], stderr_to_stdout: true)
    out
  end

  defp stub(bin, name, body) do
    File.write!(Path.join(bin, name), body)
    File.chmod!(Path.join(bin, name), 0o755)
  end

  defp mix(dir, local) do
    """
    #!/bin/bash
    echo mix-out "$@"
    exec 3<>/dev/tcp/127.0.0.1/#{local.signal}
    echo "mix $*" >&3
    read -r _ <&3
    exit "$(cat #{dir}/mix-exit 2>/dev/null || echo 0)"
    """
  end

  defp remote_heavy(remote, bin) do
    # `env` takes its `-u` options before the assignments.
    {unset, set} =
      Enum.split_with([{"PATH", bin <> ":" <> System.get_env("PATH", "")} | remote.env], fn
        {_name, value} -> value == nil
      end)

    env =
      Enum.map_join(unset, " ", fn {name, nil} -> "-u #{name}" end) <>
        " " <> Enum.map_join(set, " ", fn {name, value} -> "#{name}=#{sh_quote(value)}" end)

    script = """
    Application.ensure_all_started(:mix)
    Gatehouse.Config.put_override(:root, #{inspect(remote.dir)})
    Mix.Tasks.Gatehouse.Heavy.run(System.argv())
    """

    paths = Enum.map_join(:code.get_path(), " ", &"-pa #{sh_quote(to_string(&1))}")

    """
    #!/bin/bash
    cd #{sh_quote(remote.dir)}
    exec env #{env} elixir #{paths} -e #{sh_quote(script)} "$@"
    """
  end

  defp ssh(dir, bin) do
    """
    #!/bin/bash
    while [ "$1" = "-o" ]; do shift 2; done
    host="$1"; shift
    echo "$host $*" >> #{dir}/ssh-calls
    [ -f #{dir}/slow ] && sleep 30
    [ "$1" = lagrange-lane-gate ] || exit 255
    repo="$2"; shift 2
    if [ "$1" = heavy ]; then
      shift
      exec #{bin}/remote-heavy "$@"
    fi
    cat > #{dir}/received.bundle
    [ -x #{dir}/remote-hook ] && #{dir}/remote-hook "$1"
    if [ -f #{dir}/remote-refuse ]; then cat #{dir}/remote-refuse >&2; exit 75; fi
    echo "lane-gate: seat 1 of $repo runs tree $(cat #{dir}/remote-tree 2>/dev/null) in lagrange-runs.slice as unit"
    echo "remote-out $1"
    echo "$1:"
    exit "$(cat #{dir}/remote-exit 2>/dev/null || echo 0)"
    """
  end

  defp sh_quote(text), do: "'" <> String.replace(text, "'", "'\\''") <> "'"

  @doc "The local seat's run log of `id`."
  def log(context, id) do
    case File.read(Path.join(context.queue, "#{id}.log")) do
      {:ok, text} -> text
      _ -> ""
    end
  end
end
