defmodule Lagrange.ModelAccess.DelegatedStdinTest do
  @moduledoc """
  The launched child gets EOF on stdin, and 3 seconds a call is what it costs
  not to (028 T035).

  ## The defect, which was reported and not read

  Phase 7's failed run wrote 212 bytes. Everyone read the second half — the
  `EPERM` — and nobody read the first:

      Warning: no stdin data received in 3s, proceeding without it.

  The CLI was then handed its whole prompt in argv and read nothing from stdin,
  but a `Port.open`ed child inherits the BEAM's stdin **pipe**: not a tty, and
  not at EOF, so the CLI waits its full timeout before proceeding. Every model
  call paid it. At bullet 4's width that is 6 variants × 6 agents × 3 s, and
  `mix axonn.run.trace` corroborated it independently — `started_at` →
  `terminated_at` of 3.77 s for a run that produced nothing.

  ## ⚠️ Measured with a stand-in, because this suite may not run the real binary

  `/bin/cat` is the whole experiment: given a pipe nobody writes to it never
  exits, and given `/dev/null` it reaches EOF and exits 0 immediately. That is
  the same fork the CLI takes, minus the 3-second timeout that makes the CLI's
  version survivable — which is exactly why the CLI's version went unnoticed
  for three runs and this one cannot.

  ## ⚠️ The control is the point

  A test that only launches `cat` and watches it exit passes on any host where
  something else closes stdin. So the second test rebuilds the **same** launch
  with the stdin layer removed and requires it to hang. The two differ in
  nothing but the fix.
  """
  use Lagrange.ModelAccess.TestSupport.DelegatedCliCase, async: true
  # guards: 007c1714c, a launched child waited 3 seconds on stdin that never closed

  alias Lagrange.ModelAccess.Cli.Launch

  # Generous beside the ~30 ms a redirected child takes, and far under the 3 s
  # the defect costs: nothing between the two readings is ambiguous.
  @exit_deadline_ms 5_000

  # Long enough that a child which is genuinely waiting on stdin is still
  # waiting, short enough that the control does not dominate the suite.
  @hang_window_ms 2_000

  describe "🔒 a launched child is not left waiting on stdin (T035)" do
    @tag subject: "Lagrange.ModelAccess.Cli.Launch/child-reads-stdin-sees-eof"
    test "a child that reads stdin sees EOF and exits", ctx do
      opts = Launch.port_options("/bin/cat", [], with_storage([], ctx))
      port = Port.open({:spawn_executable, Launch.wrapper_path()}, opts)

      {elapsed_ms, status} = await_exit(port, @exit_deadline_ms)

      assert status == 0, """
      The child did not exit cleanly on stdin EOF: #{inspect(status)}.

      `:timeout` here means it is still waiting for input that will never
      arrive. That is the Phase 7 defect: the CLI's own version of this wait is
      bounded at 3 s, so it looks like a slow model rather than a stall.
      """

      assert elapsed_ms < 1_000, """
      The child took #{elapsed_ms} ms to see EOF. `/dev/null` is at EOF on the
      first read, so anything approaching a second means the redirect is not
      reaching the process that reads.
      """
    end

    # Built by removing the stdin layer from the options the shipping path just
    # produced, rather than by hand-assembling a launch: everything else -- the
    # wrapper flags, the confinement profile, the env, the working
    # directory -- is byte-identical to the test above, so the difference in
    # outcome has one cause.
    @tag subject: "Lagrange.ModelAccess.Cli.Launch/without-redirect-same-child-hangs"
    test "and without the redirect the same child hangs, which is the defect", ctx do
      opts =
        Launch.port_options("/bin/cat", [], with_storage([], ctx))
        |> Enum.map(fn
          {:args, args} -> {:args, strip_stdin_layer(args)}
          other -> other
        end)

      port = Port.open({:spawn_executable, Launch.wrapper_path()}, opts)

      assert {_elapsed, :timeout} = await_exit(port, @hang_window_ms), """
      The child exited without the redirect, so the test above proves nothing:
      something other than this fix is closing the child's stdin, and the fix
      could be deleted with the suite still green.
      """

      # `Port.close/1` is the backend's own teardown: stdin EOF to the wrapper,
      # then its SIGTERM -> delay -> SIGKILL in C. Nothing is signalled by
      # pattern here, and nothing is left behind.
      close(port)
    end
  end

  # The prompt rides stdin, not argv. MEASURED 2026-09-16 in production: a
  # ~300 KB designer prompt as one `-p` argument hit Linux's per-string
  # `MAX_ARG_STRLEN` (131072 bytes) and the child never started (`E2BIG`, exit
  # 7). A redirect from a file has no such ceiling on any host.
  describe "🔒 a prompt is delivered on the child's stdin" do
    @tag subject: "Lagrange.ModelAccess.Cli.Launch/child-reads-whole-prompt-byte"
    test "the child reads the whole prompt, byte for byte, and sees EOF", ctx do
      prompt = String.duplicate("0123456789abcdef", 20_000) <> "\nend of prompt"

      opts =
        Launch.port_options("/bin/cat", [], with_storage([prompt: prompt], ctx))

      port = Port.open({:spawn_executable, Launch.wrapper_path()}, opts)

      assert {output, 0} = collect(port, @exit_deadline_ms)
      assert byte_size(output) == byte_size(prompt)
      assert output == prompt

      refute Enum.any?(opts[:args], &(&1 == prompt)),
             "the prompt is still on the argument list, where Linux caps one string at 131072 bytes"
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Launch/file-carried-outlive-launch"
    test "the file that carried it does not outlive the launch", ctx do
      opts =
        Launch.port_options("/bin/cat", [], with_storage([prompt: "hello"], ctx))

      port = Port.open({:spawn_executable, Launch.wrapper_path()}, opts)

      assert {"hello", 0} = collect(port, @exit_deadline_ms)

      leftovers =
        ctx
        |> storage_path()
        |> Path.join("**/*prompt*")
        |> Path.wildcard(match_dot: true)

      assert leftovers == [], "the prompt was left on disk: #{inspect(leftovers)}"
    end
  end

  describe "the shape that carries it" do
    @tag subject: "Lagrange.ModelAccess.Cli.Launch/redirect-applied-wrapper-child-never"
    test "the redirect is applied to the wrapper's child, never to the port", ctx do
      opts = Launch.port_options("/bin/cat", [], with_storage([], ctx))

      refute :in in opts, """
      The port itself was opened input-only. That closes the descriptor
      `acknowledge/2` writes muontrap's flow-control acks on (`port.ex:114-127`)
      and the one whose EOF is muontrap's orphan-prevention signal
      (`muontrap.c:870-874`) -- so the launch would stall after one stdio window
      and a cancelled run would lose its reaping.
      """

      refute :nouse_stdio in opts
      assert :use_stdio in opts
    end
  end

  # Everything after the wrapper's own `--`, with the four tokens the stdin
  # layer contributes taken back off.
  #
  # ⚠️ Rebuilt with `Enum.map/2` rather than `Keyword.update!/3`: `port_options/3`
  # returns a `Port.open` option list, and `:use_stdio`/`:binary`/`:stream` are
  # bare atoms in it, which every `Keyword` function refuses.
  defp strip_stdin_layer(args) do
    {wrapper_flags, ["--", _shell, "-c", _script, "sh" | confined]} =
      Enum.split_while(args, &(&1 != "--"))

    wrapper_flags ++ ["--"] ++ confined
  end

  defp await_exit(port, timeout_ms) do
    started = System.monotonic_time(:millisecond)
    do_await(port, started, started + timeout_ms)
  end

  defp do_await(port, started, deadline) do
    remaining = max(deadline - System.monotonic_time(:millisecond), 0)

    receive do
      {^port, {:data, data}} ->
        Lagrange.ModelAccess.Cli.Events.acknowledge(port, byte_size(data))
        do_await(port, started, deadline)

      {^port, {:exit_status, status}} ->
        {System.monotonic_time(:millisecond) - started, status}
    after
      remaining -> {System.monotonic_time(:millisecond) - started, :timeout}
    end
  end

  defp collect(port, timeout_ms, acc \\ []) do
    receive do
      {^port, {:data, data}} ->
        Lagrange.ModelAccess.Cli.Events.acknowledge(port, byte_size(data))
        collect(port, timeout_ms, [acc | data])

      {^port, {:exit_status, status}} ->
        {IO.iodata_to_binary(acc), status}
    after
      timeout_ms ->
        close(port)
        {IO.iodata_to_binary(acc), :timeout}
    end
  end

  defp close(port) do
    Port.close(port)
    :ok
  rescue
    ArgumentError -> :ok
  end
end
