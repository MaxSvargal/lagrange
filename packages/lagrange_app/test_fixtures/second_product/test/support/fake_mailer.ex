defmodule SecondProduct.FakeMailer do
  @moduledoc false
  @behaviour SecondProduct.Mailer

  @impl true
  def deliver(message), do: send(self(), {:delivered, message}) && :ok
end
