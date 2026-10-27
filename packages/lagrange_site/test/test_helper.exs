{:ok, _tasks} = Task.Supervisor.start_link(name: LagrangeSite.TestTasks)
ExUnit.start()

Gatehouse.Tests.Recorder.attach()

if mutant = System.get_env("GATEHOUSE_MUTANT"), do: Code.require_file(mutant)
