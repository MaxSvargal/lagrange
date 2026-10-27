defmodule Lagrange.ModelAccess.InvocationSize.AnOversizedInvocationNeverSpawnsTest do
  @moduledoc """
  `{#model-access/FR-017/S1}` — an invocation whose arguments exceed the host's
  limit is refused before a process is spawned, and the refusal names the size
  and the limit.

  ⚠️ `@moduletag`, not `@tag`: under `--only scenario:<id>` an untagged test in
  a selected file does not run, and a file executing zero tests is exit 3
  rather than a pass.

  ## Why a property rather than a table

  The input space is a SIZE and the defect class is an off-by-one at the
  boundary or a comparison written the wrong way round. A table tests the sizes
  the author thought of; `stream_data` generates the ones around the limit they
  did not.

  MEASURED 2026-09-03, Studio session `01a0676d-6c8f-75fb-8b66-1e3272e5ec62`: a
  `:designer` variant carried `exit_status: 7`. Errno 7 is `E2BIG`, `ARG_MAX` on
  that host is `1048576`, and the composed prompt was ~3.43 MB — reported as a
  producer that went quiet.

  ⚠️ The second property is the one the outage needed. A check written against
  `byte_size(prompt)` passes every case in the first and still hands the kernel
  a list over the ceiling: nothing measured what was actually composed.

  Sliced out of `Lagrange.ModelAccess.InvocationSizeTest` on 2026-09-12.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Lagrange.ModelAccess.Cli.Args

  # Large enough that the fixed flags do not dominate it, small enough that a
  # few hundred generated prompts cost nothing.
  @limit 4_096

  @tag subject: "Lagrange.ModelAccess.Cli.Args/argument-list-over-maximum-never"
  property "an argument list over the maximum is never returned, and every refusal names its size" do
    check all(prompt_bytes <- integer(0..8_192), max_runs: 200) do
      prompt = String.duplicate("a", prompt_bytes)

      case safely(prompt, max_arg_bytes: @limit) do
        {:ok, args} ->
          # Invariant 1. What comes back is spawnable -- returning an oversized
          # list is the bug, whatever is logged.
          assert Args.arg_bytes(args) <= @limit

        {:refused, message} ->
          # Invariant 2. The refusal names a size that genuinely exceeded the
          # limit -- and names the limit too, because an operator told only
          # "too big" cannot tell whether they are 3 KB or 3 MB over.
          assert [size] = Regex.run(~r/is (\d+) bytes/, message, capture: :all_but_first)
          assert String.to_integer(size) > @limit
          assert message =~ "#{@limit}-byte maximum"
      end
    end
  end

  @tag subject: "Lagrange.ModelAccess.Cli.Args/refusal-fires-composed-list-prompt"
  property "the refusal fires on the composed list, not on the prompt alone" do
    check all(prompt_bytes <- integer(0..64), max_runs: 25) do
      prompt = String.duplicate("b", prompt_bytes)
      limit = prompt_bytes

      assert {:refused, message} = safely(prompt, max_arg_bytes: limit)
      assert message =~ "#{limit}-byte maximum"
    end
  end

  defp safely(prompt, opts) do
    {:ok, Args.invocation_args(prompt, opts)}
  rescue
    error in ArgumentError -> {:refused, Exception.message(error)}
  end
end
