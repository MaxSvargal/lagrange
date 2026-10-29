defmodule Mix.Tasks.Lagrange.Doctor do
  use Boundary, classify_to: Lagrange.Platform.Application
  @shortdoc "Runs the boot checks without starting the product"

  @moduledoc """
  Runs every check the release runs at boot, without starting the supervision
  tree, and prints one `ok|warn|fail|skip CHECK DETAIL` line each; a failing
  line ends with the key or command that fixes it (`platform/FR-073`). Exits
  non-zero when a check fails. Prints key names, never their values.

      mix lagrange.doctor [--json] [--env ENV] [--skip CHECK]...

  `--json` prints the results as a JSON list of `check`, `status` and `fix`.
  `--env prod` runs the checks under that Mix env, reading its
  `config/runtime.exs` from the shell's environment. `--skip CHECK` leaves a
  check out, printed as `skip`.
  """
  use Mix.Task

  @switches [json: :boolean, env: :string, skip: :keep]

  @impl Mix.Task
  def run(argv) do
    {opts, _args, _invalid} = OptionParser.parse(argv, strict: @switches)

    case opts[:env] do
      env when is_binary(env) and env != "" ->
        if env == to_string(Mix.env()), do: diagnose(opts), else: rerun(env, argv)

      _none ->
        diagnose(opts)
    end
  end

  defp diagnose(opts) do
    Mix.Task.run("app.config")
    results = Lagrange.Platform.Application.diagnose(Keyword.get_values(opts, :skip))

    if opts[:json],
      do: Mix.shell().info(JSON.encode!(results)),
      else: Enum.each(results, &Mix.shell().info(Lagrange.Platform.Application.line(&1)))

    if Enum.any?(results, &(&1.status == :fail)), do: exit({:shutdown, 1}), else: :ok
  end

  defp rerun(env, argv) do
    {_out, status} =
      System.cmd("mix", ["lagrange.doctor" | without_env(argv)],
        env: [{"MIX_ENV", env}],
        into: IO.stream(),
        stderr_to_stdout: true
      )

    if status != 0, do: exit({:shutdown, status}), else: :ok
  end

  defp without_env(["--env", _env | rest]), do: without_env(rest)
  defp without_env(["--env=" <> _env | rest]), do: without_env(rest)
  defp without_env([arg | rest]), do: [arg | without_env(rest)]
  defp without_env([]), do: []
end
