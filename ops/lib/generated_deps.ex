defmodule Ops.GeneratedDeps do
  @moduledoc """
  Fills the run's dependency cache for test-generated apps before the
  machine-global lanes start, and names it to every lane (`testing/FR-042`).
  """

  @var "AXONN_GENERATED_DEPS"
  @fill ~S[Lagrange.TestKit.GeneratedApp.fill_cache!() |> Enum.each(&IO.puts("generated deps: " <> &1))]

  @doc "The variable that names the run's cache to a lane."
  def var, do: @var

  @doc """
  Fills the cache under `dir` online, from `apps/axonn` in the test
  environment. Returns `{:ok, env}` for the lanes, or `{:error, output}`.
  """
  @spec fill(Path.t(), Path.t()) :: {:ok, [{String.t(), String.t()}]} | {:error, String.t()}
  def fill(dir, root) do
    File.mkdir_p!(dir)

    case System.cmd("mix", ["run", "--no-start", "-e", @fill],
           cd: Path.join(root, "apps/axonn"),
           env: [{"MIX_ENV", "test"}, {@var, dir}],
           stderr_to_stdout: true
         ) do
      {_output, 0} -> {:ok, [{@var, dir}]}
      {output, status} -> {:error, "exit #{status}\n" <> output}
    end
  end
end
