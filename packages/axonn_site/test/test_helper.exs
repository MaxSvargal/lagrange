{:ok, _tasks} = Task.Supervisor.start_link(name: AxonnSite.TestTasks)
ExUnit.start()

if mutant = System.get_env("AXONN_MUTANT"), do: Code.require_file(mutant)
