defmodule Lagrange.Loop.StablePrefixTest do
  # protects: coding-loop/FR-2162 coder sessions keep what varies out of the
  # cached prefix and cap a Bash output at the product's setting.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Agent.Cli

  defp coder_request(dir, config) do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: config)
    {{:ok, :converged, _loop}, script} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])
    [request] = ScriptedAgent.requests(script)
    request
  end

  defp env(request), do: JSON.decode!(request.settings)["env"]

  @tag scenario: "coding-loop/FR-2162/S1"
  test "the defaults", %{dir: dir} do
    request = coder_request(dir, "[]")

    assert "--exclude-dynamic-system-prompt-sections" in Cli.args(request, "s1")

    assert %{
             "CLAUDE_CODE_DISABLE_GIT_INSTRUCTIONS" => "1",
             "CLAUDE_CODE_PROMPT_CACHE_TTL" => "1h",
             "BASH_MAX_OUTPUT_LENGTH" => "15000",
             "BASH_DEFAULT_TIMEOUT_MS" => "600000"
           } = env(request)
  end

  @tag scenario: "coding-loop/FR-2162/S2"
  test "a product's output cap", %{dir: dir} do
    assert env(coder_request(dir, "[bash_output_chars: 40000]"))["BASH_MAX_OUTPUT_LENGTH"] ==
             "40000"
  end
end
