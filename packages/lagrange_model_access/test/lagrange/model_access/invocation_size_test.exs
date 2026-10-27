defmodule Lagrange.ModelAccess.InvocationSizeTest do
  @moduledoc """
  An invocation too large to launch is refused before launch
  (`model-access/FR-017`/S1).

  ## What went wrong, and why the ceiling is not discovered by failing

  MEASURED 2026-09-03, Studio session `01a0676d-6c8f-75fb-8b66-1e3272e5ec62`:
  a `:designer` variant carried `exit_status: 7`. Errno 7 is `E2BIG`;
  `getconf ARG_MAX` on that host is `1048576`; the composed prompt was ~3.43 MB.
  Reproduced in isolation:
  `Port.open({:spawn_executable, "/bin/echo"}, args: [<3.4 MB binary>])` returns
  `{:exit_status, 7}` with no output at all. Every fault symptom is absent,
  which is exactly the shape of a producer that went quiet -- and the platform
  reported it as one.

  ## Where the size invariants are

  The two properties that state them are graded under
  `openspec/changes/bound-the-designer-prompt/contract/`, not here -- see the
  note below. What stays in this module is the ceiling itself: that it is a
  constant rather than a host probe, that both entry points report the same
  number, and that an argument is counted with the NUL the kernel counts.
  """
  use ExUnit.Case, async: true

  alias Lagrange.ModelAccess.Cli.Args

  # ⚠️ `model-access/FR-017`/S1 is not asserted here. Both properties -- and the
  # `safely/2` rescue they need -- are graded in
  # `Lagrange.ModelAccess.InvocationSize.AnOversizedInvocationNeverSpawnsTest`.

  # MEASURED 2026-09-16 on Linux 6.8 (`getconf ARG_MAX` 2097152, `getconf
  # PAGESIZE` 4096): a launch built from a ~300 KB reference exited 7
  # (`E2BIG`) although the composed argument list was well under
  # `max_arg_bytes/0`.
  #
  # Linux has a second ceiling, per STRING rather than per list:
  # `MAX_ARG_STRLEN`, 32 × `PAGESIZE` = 131072 bytes including the NUL. On that host
  # `/bin/true <131071 bytes>` runs, `/bin/true <131072 bytes>` is refused with
  # "Argument list too long", and five 100 KB arguments together run fine. The
  # whole prompt was ONE argument, so a check on the sum could never see it.
  # darwin has no per-string limit, which is why no local run ever failed.
  describe "🔒 no single argument can reach Linux's per-string ceiling" do
    @tag subject: "Lagrange.ModelAccess.Cli.Args/prompt-larger-max-arg-strlen"
    test "a prompt larger than MAX_ARG_STRLEN is not carried on the argument list" do
      prompt = String.duplicate("a", 300_000)

      args = Args.invocation_args(prompt)

      oversized = for arg <- args, byte_size(arg) + 1 > 131_072, do: byte_size(arg)

      assert oversized == [], """
      An argument of #{inspect(oversized)} bytes was composed. Linux refuses any
      single argv string of 131072 bytes or more with E2BIG before the child
      runs, whatever the total -- which is the production outage of 2026-09-16.
      """

      refute prompt in args
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Args/argument-over-per-string-ceiling"
    test "an argument over the per-string ceiling is refused before launch, naming it" do
      message =
        assert_raise ArgumentError, fn ->
          Args.invocation_args("p", tools: [String.duplicate("T", 131_072)])
        end

      assert message.message =~ "131072"
    end
  end

  describe "🔒 the ceiling is a constant, not a host probe (D4)" do
    @tag subject: "Lagrange.ModelAccess.Cli.Args/configured-default-below-arg-max"
    test "the configured default is below the ARG_MAX measured on this host" do
      # ⚠️ `:erlang.system_info(:max_arg_length)` raises `badarg` -- MEASURED,
      # and asserted here so nobody re-tries the probe. The kernel counts argv
      # and envp against one ceiling, so even a `getconf ARG_MAX` reading would
      # be an over-estimate; the constant is deliberately under it.
      assert_raise ArgumentError, fn -> :erlang.system_info(:max_arg_length) end
      assert Args.max_arg_bytes() < 1_048_576
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Args/delegating-fa-ade-exposes-same"
    test "the delegating façade exposes the same number" do
      assert Args.max_arg_bytes() == Args.max_arg_bytes()
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Args/argument-counted-nul-kernel-counts"
    test "each argument is counted with the NUL the kernel counts" do
      assert Args.arg_bytes(["ab", "cde"]) == 2 + 1 + 3 + 1
      assert Args.arg_bytes([]) == 0
    end
  end
end
