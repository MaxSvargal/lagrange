defmodule LagrangeTestKit.Converged do
  @moduledoc """
  One converged container per test module, checked by each of its tests
  (`testing/FR-1101`).

  A spec is a map of four functions, each returning the command to run:
  `up/0` (whose trimmed output is the container's id), `converge/1`,
  `exec/2` (the id and a check's arguments) and `down/1`. `open/2`, called in
  `setup_all`, takes the caller's heavy-run turn, brings the container up,
  registers its teardown with `on_exit` and converges it once; each test then
  calls `check/3`. The teardown runs `down` after the module's last test and
  releases the turn, whether the tests pass or raise.

      setup_all do
        LagrangeTestKit.Converged.open(spec, turn: &my_turn/0)
      end

      test "the service answers", %{converged: host} do
        LagrangeTestKit.Converged.check(host, "the service answers", ["curl", "-f", url])
      end
  """
  @moduledoc tier: :public

  @enforce_keys [:id, :spec, :runner]
  defstruct [:id, :spec, :runner]

  @type command :: [String.t()]
  @type runner :: (command() -> {String.t(), non_neg_integer()})
  @type spec :: %{
          up: (-> command()),
          converge: (String.t() -> command()),
          exec: (String.t(), [String.t()] -> command()),
          down: (String.t() -> command())
        }
  @type t :: %__MODULE__{id: String.t(), spec: spec(), runner: runner()}

  @doc """
  Opens the container of `spec` for the calling module's `setup_all` and
  returns `{:ok, converged: handle, waited_ms: ms}`. `turn:` (required) is a
  function returning `{release, waited_ms}`: `release/0` is called after
  `down`. `runner:` runs a command and returns `{output, exit_status}`;
  the default is `System.cmd/3`. An `up` or `converge` that exits non-zero
  fails the module, naming the step and its output.
  """
  @spec open(spec(), keyword()) :: {:ok, keyword()}
  def open(spec, opts) do
    runner = Keyword.get(opts, :runner, &system/1)
    {release, waited_ms} = Keyword.fetch!(opts, :turn).()

    id =
      try do
        :up |> run!(runner, spec.up.()) |> String.trim()
      rescue
        error ->
          release.()
          reraise error, __STACKTRACE__
      end

    ExUnit.Callbacks.on_exit(fn ->
      try do
        run!(:down, runner, spec.down.(id))
      after
        release.()
      end
    end)

    run!(:converge, runner, spec.converge.(id))
    {:ok, converged: %__MODULE__{id: id, spec: spec, runner: runner}, waited_ms: waited_ms}
  end

  @doc "Runs the check `name` with `args` in the container; returns its output or fails naming it."
  @spec check(t(), String.t(), [String.t()]) :: String.t()
  def check(%__MODULE__{} = handle, name, args) do
    case handle.runner.(handle.spec.exec.(handle.id, args)) do
      {output, 0} ->
        output

      {output, status} ->
        raise ExUnit.AssertionError,
          message: "check #{inspect(name)} exited #{status}:\n#{output}"
    end
  end

  defp run!(step, runner, command) do
    case runner.(command) do
      {output, 0} ->
        output

      {output, status} ->
        raise ExUnit.AssertionError,
          message: "#{step} exited #{status} (#{Enum.join(command, " ")}):\n#{output}"
    end
  end

  defp system([executable | args]), do: System.cmd(executable, args, stderr_to_stdout: true)
end
