defmodule Gatehouse.HeavyRawOutputTest do
  use ExUnit.Case, async: true

  # guards: aacd5e92a, a heavy run's log held its UTF-8 output encoded a second time

  import Gatehouse.HeavyQueueFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  # A whole emoji, one split by a pause so it spans two port reads, and a byte that is no UTF-8.
  @printf "printf 'test \\360\\237\\224\\222 caf\\303\\251 \\360\\237'; sleep 1; printf '\\224\\222 \\377 end\\n'"
  @bytes "test 🔒 café 🔒 " <> <<0xFF>> <> " end\n"

  @tag subject: "Gatehouse.HeavyRun.Queue.Runner.execute/relays-the-bytes"
  test "the log and wait's tail hold the bytes the command printed", %{tmp_dir: dir} do
    context = queue(dir)
    id = enqueue_script(context, @printf)

    assert {output, 0} = heavy(context, ["wait", id])
    assert :binary.match(output, @bytes) != :nomatch, inspect(output)

    log = File.read!(Path.join(context.queue, "#{id}.log"))
    assert :binary.match(log, @bytes) != :nomatch, inspect(log)
  end

  @tag subject: "Gatehouse.HeavyRun.Queue.wait/follow-relays-the-bytes"
  test "a followed run prints the bytes as the log grows", %{tmp_dir: dir} do
    context = queue(dir)

    assert {output, 0} = heavy(context, ["--", "/bin/bash", "-c", @printf])
    assert :binary.match(output, @bytes) != :nomatch, inspect(output)
  end

  @tag subject: "Gatehouse.HeavyRun.Queue.settle/keeps-the-bytes"
  test "a settled run's log keeps the bytes from stdin", %{tmp_dir: dir} do
    context = queue(dir)
    lease = System.os_time(:second)
    claim = %{"claimed_by" => "mac", "lease" => lease}
    id = put_ticket(context, "claimed", "prepush", 10, claim)

    run = ~s|Mix.Tasks.Gatehouse.Heavy.run(["settle", "#{id}", "--by", "mac", "--exit", "1"])|
    assert {_, 0} = elixir(context, run, @printf)

    assert File.read!(Path.join(context.queue, "#{id}.log")) == @bytes
  end

  @tag subject: "Gatehouse.HeavyRun.Remote.follow/relays-the-bytes"
  test "a remote run's lines are printed as the bytes they came as", %{tmp_dir: dir} do
    context = queue(dir)
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "ssh"), "#!/bin/bash\n#{@printf}\n")
    File.chmod!(Path.join(bin, "ssh"), 0o755)
    path = {"PATH", bin <> ":" <> System.get_env("PATH", "")}

    run = ~s|{0, _} = Gatehouse.HeavyRun.Remote.follow(%{host: "h", repo: "r"}, ["x"], nil)|
    assert {@bytes, 0} = elixir(%{context | env: [path | context.env]}, run, ":")
  end

  defp elixir(context, code, input) do
    script = """
    Application.ensure_all_started(:mix)
    Gatehouse.Config.put_override(:root, #{inspect(context.dir)})
    #{code}
    """

    paths = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])
    command = "{ #{input}; } | elixir \"$@\""

    System.cmd("/bin/bash", ["-c", command, "bash" | paths ++ ["-e", script]],
      cd: context.dir,
      env: context.env
    )
  end
end
