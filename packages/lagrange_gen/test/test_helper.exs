ExUnit.start()

Gatehouse.Tests.Recorder.attach()

if mutant = System.get_env("GATEHOUSE_MUTANT"), do: Code.require_file(mutant)

stray = Path.expand("run-" <> System.pid())
ExUnit.after_suite(fn _ -> File.rm_rf(stray) end)
