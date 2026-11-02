defmodule MyAppWeb.ChatTest do
  use ExUnit.Case, async: false

  import PhoenixTest

  setup do
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(MyApp.Repo)
    Ecto.Adapters.SQL.Sandbox.mode(MyApp.Repo, {:shared, self()})
    LagrangeAi.Fake.reset()
    LagrangeAi.Limiter.clear()
    :ok
  end

  defp say(session, text) do
    within(session, "form#chat-form", fn form ->
      form |> fill_in("Message", with: text) |> click_button("Send")
    end)
  end

  test "a message gets the model's reply, sent with the owner's instructions" do
    System.put_env("AI_INSTRUCTIONS", "Answer about the bakery.")
    on_exit(fn -> System.delete_env("AI_INSTRUCTIONS") end)
    LagrangeAi.Fake.script([%{text: "We bake every morning."}])

    Phoenix.ConnTest.build_conn()
    |> visit("/chat")
    |> say("When do you bake?")
    |> assert_has("[data-chat=message][data-role=user]", text: "When do you bake?")
    |> assert_has("[data-chat=message][data-role=assistant]",
      text: "We bake every morning.",
      timeout: 5_000
    )

    assert [%{"system" => "Answer about the bakery.", "stream" => true}] =
             LagrangeAi.Fake.requests()
  end

  test "a message past the hourly limit says when to write again and is not sent" do
    System.put_env("AI_VISITOR_MESSAGES_PER_HOUR", "1")
    on_exit(fn -> System.delete_env("AI_VISITOR_MESSAGES_PER_HOUR") end)

    Phoenix.ConnTest.build_conn()
    |> visit("/chat")
    |> say("one")
    |> assert_has("[data-chat=message][data-role=assistant]", text: "OK.", timeout: 5_000)
    |> say("two")
    |> assert_has("[data-chat=message][data-role=notice]",
      text: "You can write again at",
      timeout: 5_000
    )

    assert length(LagrangeAi.Fake.requests()) == 1
  end

  test "the owner reads the conversations, and a visitor cannot" do
    Phoenix.ConnTest.build_conn()
    |> visit("/chat")
    |> say("Is there parking?")
    |> assert_has("[data-chat=message][data-role=assistant]", text: "OK.", timeout: 5_000)

    Phoenix.ConnTest.build_conn()
    |> LagrangeTestKit.ConnCase.as_owner(:my_app)
    |> visit("/owner/chats")
    |> assert_has("[data-chat=conversation]", text: "Is there parking?")

    assert Phoenix.ConnTest.build_conn()
           |> Phoenix.ConnTest.dispatch(MyAppWeb.Endpoint, :get, "/owner/chats", nil)
           |> Map.get(:status) == 401
  end
end
