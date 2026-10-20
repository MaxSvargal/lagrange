# `:integration_docker` runs where a Docker daemon answers, and is excluded
# where none does. `find_executable/1` first: a missing binary makes
# `System.cmd/3` raise.
docker? =
  not is_nil(System.find_executable("docker")) and
    match?({_, 0}, System.cmd("docker", ["info"], stderr_to_stdout: true))

ExUnit.start(exclude: if(docker?, do: [], else: [:integration_docker]))

if System.get_env("AXONN_TEST_PASSES") do
  Code.require_file("../../../ops/lib/test_closure/recorder.ex", __DIR__)
  Ops.TestClosure.Recorder.attach()
end

if mutant = System.get_env("AXONN_MUTANT"), do: Code.require_file(mutant)
