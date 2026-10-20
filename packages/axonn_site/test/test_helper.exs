{:ok, _tasks} = Task.Supervisor.start_link(name: AxonnSite.TestTasks)
ExUnit.start()

if System.get_env("AXONN_TEST_PASSES") do
  Code.require_file("../../../ops/lib/test_closure/recorder.ex", __DIR__)
  Ops.TestClosure.Recorder.attach()
end

if mutant = System.get_env("AXONN_MUTANT"), do: Code.require_file(mutant)
