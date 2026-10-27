defmodule SecondProduct.Mailer do
  @moduledoc "The product's one port."
  @callback deliver(map()) :: :ok | {:error, term()}

  def impl, do: LagrangeApp.Port.impl(:mailer, SecondProduct.Mailer.Smtp)
end

defmodule SecondProduct.Mailer.Smtp do
  @moduledoc false
  @behaviour SecondProduct.Mailer

  @impl true
  def deliver(_message), do: {:error, :no_smtp_in_this_fixture}
end
