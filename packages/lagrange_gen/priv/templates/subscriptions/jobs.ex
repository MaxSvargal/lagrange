defmodule MyApp.Billing.Jobs do
  @moduledoc """
  The job runner renewals run on: Oban, with the AshOban triggers. Where
  the migrations run after the application starts, as in its tests, it
  starts from `start/0` once they ran.
  """

  def child_spec(_opts) do
    if Application.get_env(:my_app, __MODULE__)[:after_migrations],
      do: Supervisor.child_spec(Task.child_spec(fn -> :ok end), id: __MODULE__),
      else: oban()
  end

  def start, do: Supervisor.start_child(MyApp.Supervisor, oban())

  defp oban do
    config =
      AshOban.config(
        Application.fetch_env!(:my_app, :ash_domains),
        Application.fetch_env!(:my_app, Oban)
      )

    Supervisor.child_spec({Oban, config}, id: Oban)
  end
end
