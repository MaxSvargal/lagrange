# `:integration_docker` runs where a Docker daemon answers, and is excluded
# where none does. `find_executable/1` first: a missing binary makes
# `System.cmd/3` raise.
docker? =
  not is_nil(System.find_executable("docker")) and
    match?({_, 0}, System.cmd("docker", ["info"], stderr_to_stdout: true))

ExUnit.start(exclude: if(docker?, do: [], else: [:integration_docker]))

Gatehouse.Tests.Recorder.attach()

if mutant = System.get_env("GATEHOUSE_MUTANT"), do: Code.require_file(mutant)
