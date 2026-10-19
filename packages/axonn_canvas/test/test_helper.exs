ExUnit.start(capture_log: true)

if mutant = System.get_env("AXONN_MUTANT"), do: Code.require_file(mutant)
