defmodule Lagrange.Loop.PrivateBuild do
  @moduledoc """
  A private build for a read-only gate command (`coding-loop/FR-450`): a
  command the `loop: [read_only:]` list of `.gatehouse.exs` names, started
  while another process holds Mix's build lock on the checkout's
  `_build/<env>`, runs with `MIX_BUILD_PATH` on a copy of that build at
  `<checkout>/_build_<os pid>_<n>`, removed when it ends. Any other command
  keeps `_build/` and waits on its lock as Mix makes it.
  """
  @moduledoc tier: :internal

  @env "test"

  @doc """
  Calls `fun` with the environment `command` runs in under `dir`: `[]`, or
  `[{"MIX_BUILD_PATH", private}]` for a command in `read_only` beside a held
  lock. `fun`'s result.
  """
  @spec run(Path.t(), String.t(), [String.t()], ([{String.t(), String.t()}] -> result)) ::
          result
        when result: term()
  def run(dir, command, read_only, fun) do
    build = Path.join([dir, "_build", @env])

    if command in read_only and held?(build) do
      private = Path.join(dir, "_build_#{System.pid()}_#{System.unique_integer([:positive])}")

      try do
        copy(build, private)
        fun.([{"MIX_BUILD_PATH", private}])
      after
        File.rm_rf(private)
      end
    else
      fun.([])
    end
  end

  @doc "Whether a process other than this one holds Mix's build lock on `build`."
  @spec held?(Path.t()) :: boolean()
  def held?(build) do
    if Code.ensure_loaded?(Mix.Sync.Lock) do
      {_pid, ref} =
        spawn_monitor(fn ->
          Mix.Sync.Lock.with_lock(build, fn -> :free end, on_taken: fn _os_pid -> exit(:held) end)
        end)

      receive do
        {:DOWN, ^ref, :process, _, reason} -> reason == :held
      end
    else
      false
    end
  end

  # A plain copy; each relative link Mix wrote under `lib/<app>/` points
  # from the copy where it pointed from `build`.
  defp copy(build, private) do
    File.cp_r!(build, private)

    for link <- Path.wildcard(Path.join(private, "lib/*/*")),
        {:ok, target} <- [:file.read_link(link)],
        target = to_string(target),
        Path.type(target) == :relative do
      from = Path.join(build, Path.relative_to(Path.dirname(link), private))
      File.rm!(link)
      File.ln_s!(Path.expand(target, from), link)
    end

    :ok
  end
end
