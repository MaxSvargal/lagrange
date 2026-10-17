{:ok, _} =
  Supervisor.start_link([{Phoenix.PubSub, name: Axonn.Platform.PubSub}], strategy: :one_for_one)

{:ok, _} = Axonn.Platform.Supervisor.start_link()
{:ok, _} = Axonn.ModelAccess.Supervisor.start_link()

ExUnit.start()
