defmodule Lagrange.Hosting.Test.MailCase do
  @moduledoc "Helpers for the suites that send mail through the submission gate (`sandbox/FR-1565`)."

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Hosting.Mail
  alias Lagrange.Hosting.Mail.Gate
  alias Lagrange.Hosting.Project

  @doc "A project of a new owner."
  def project(name \\ "bakery") do
    Ash.create!(Project, %{owner_ref: Ash.UUID.generate(), name: name},
      action: :create,
      authorize?: false
    )
  end

  @doc """
  Starts a gate on a free port and points the settings at it. The relay
  answers `reply` for every message and tells the test about it.
  """
  def start_gate(test, opts \\ []) do
    ref = {:gate, System.unique_integer([:positive])}
    test_pid = self()
    reply = Keyword.get(opts, :reply, {:ok, %{}})

    ExUnit.Callbacks.start_supervised!(
      {Gate, ref: ref, port: 0, bind: {127, 0, 0, 1}, caller: test_pid},
      id: ref
    )

    with_config(:lagrange_hosting, [
      {Mail,
       [
         gate_host: "127.0.0.1",
         gate_port: Gate.port(ref),
         application_domain: "apps.example.test",
         relay: fn from, recipients, raw ->
           send(test_pid, {:relay, from, recipients, raw})
           reply
         end
       ] ++ Keyword.get(opts, :settings, [])}
    ])

    test
  end

  @doc "The names an environment of `project` carries, by name."
  def names(project),
    do: Mail.deliverables(project.id, project.owner_ref) |> Map.new(&{&1.name, &1.secret})

  @doc "Sends one message with Swoosh's SMTP adapter using `names`."
  def send_mail(names, opts \\ []) do
    from = Keyword.get_lazy(opts, :from, fn -> names["MAIL_FROM"] end)

    email =
      Swoosh.Email.new(
        from: from,
        to: Keyword.get(opts, :to, "customer@example.test"),
        subject: "Your order",
        text_body: "It is ready."
      )

    Swoosh.Adapters.SMTP.deliver(email,
      relay: names["SMTP_HOST"],
      port: String.to_integer(names["SMTP_PORT"]),
      username: Keyword.get(opts, :username, names["SMTP_USERNAME"]),
      password: Keyword.get(opts, :password, names["SMTP_PASSWORD"]),
      auth: :always,
      tls: :never,
      ssl: false,
      no_mx_lookups: true,
      retries: 0
    )
  end

  @doc "The header `name` of a raw message."
  def header(raw, name) do
    [head | _body] = String.split(raw, "\r\n\r\n", parts: 2)

    head
    |> String.replace(~r/\r\n[ \t]+/, " ")
    |> String.split("\r\n")
    |> Enum.find_value(fn line ->
      case String.split(line, ":", parts: 2) do
        [field, value] ->
          if String.downcase(field) == String.downcase(name), do: String.trim(value)

        _other ->
          nil
      end
    end)
  end
end
