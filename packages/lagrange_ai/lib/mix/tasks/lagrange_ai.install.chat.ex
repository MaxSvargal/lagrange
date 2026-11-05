if Code.ensure_loaded?(Igniter) and Code.ensure_loaded?(LagrangeGen) do
  defmodule Mix.Tasks.LagrangeAi.Install.Chat do
    use Boundary, classify_to: LagrangeAi
    @example "mix lagrange_ai.install.chat"
    @moduledoc """
    Adds a chat at `/chat` that answers from the owner's instructions: the `ChatConversation` and `ChatMessage` resources in
    `<App>.Content`, `<App>.Chat`, the streaming `ChatLive`, the owner's
    `/owner/chats` page, the per-person limits and their tests on
    `LagrangeAi.Fake`.

    ```bash
    #{@example}
    ```
    """
    @moduledoc tier: :public
    @shortdoc "Adds a chat answering from the owner's instructions"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{group: :lagrange, example: @example}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      prefix = LagrangeGen.prefix(igniter)
      web_module = LagrangeGen.web(igniter)
      dir = LagrangeGen.web_dir(igniter)

      {who?, igniter} =
        Igniter.Project.Module.module_exists(igniter, Module.concat(web_module, Who))

      spell = &LagrangeGen.spell(igniter, &1)
      conversation = LagrangeGen.resource(igniter, ChatConversation)
      message = LagrangeGen.resource(igniter, ChatMessage)

      igniter
      |> Igniter.compose_task("lagrange_gen.gen.backend", [])
      |> LagrangeGen.create_module(conversation, spell.(template("chat/conversation.ex")))
      |> LagrangeGen.create_module(message, spell.(template("chat/message.ex")))
      |> Ash.Domain.Igniter.add_resource_reference(LagrangeGen.domain(igniter), conversation)
      |> Ash.Domain.Igniter.add_resource_reference(LagrangeGen.domain(igniter), message)
      |> LagrangeGen.create_module(Module.concat(prefix, Chat), spell.(template("chat/chat.ex")))
      |> LagrangeGen.create_module(
        Module.concat(web_module, ChatLive),
        spell.(template("chat/live.ex", who?: who?))
      )
      |> LagrangeGen.create_module(
        Module.concat(web_module, ChatsController),
        spell.(template("chat/chats_controller.ex"))
      )
      |> LagrangeGen.create_module(
        Module.concat(web_module, ChatsHTML),
        spell.(template("chat/chats_html.ex"))
      )
      |> routes(dir)
      |> LagrangeGen.insert(
        LagrangeGen.module_path(igniter, Module.concat(web_module, OwnerHTML)),
        "/owner/chats",
        "<ul class=\"owner-pages\">\n",
        "<ul class=\"owner-pages\">\n    <li><a href=\"/owner/chats\">Chats</a></li>\n"
      )
      |> LagrangeGen.append("config/test.exs", "LagrangeAi.Fake", """

      config :lagrange_ai, req_options: [plug: LagrangeAi.Fake]
      """)
      |> LagrangeGen.append("AGENTS.md", "\n## Chat\n", guide())
      |> LagrangeGen.create_module(
        Module.concat(web_module, ChatTest),
        spell.(template("chat/chat_test.exs")),
        :test
      )
    end

    defp template(file, flags \\ []), do: LagrangeGen.Template.read(:lagrange_ai, file, flags)

    defp routes(igniter, dir) do
      router = dir <> "/router.ex"

      igniter
      |> LagrangeGen.browser_routes("ChatLive", [~s(live "/chat", ChatLive)])
      |> LagrangeGen.insert(
        router,
        "ChatsController",
        "    get \"/\", OwnerController, :index\n",
        "    get \"/\", OwnerController, :index\n    get \"/chats\", ChatsController, :index\n"
      )
      |> LagrangeGen.insert(
        router,
        "plug :visitor",
        "    plug :frame_headers\n",
        "    plug :frame_headers\n    plug :visitor\n"
      )
      |> LagrangeGen.insert(
        router,
        "defp visitor(conn",
        ~r/\nend\s*\z/,
        "\n\n" <> LagrangeGen.Base.visitor_plug() <> "end\n"
      )
    end

    defp guide do
      """

      ## Chat

      `/chat` answers from `AI_INSTRUCTIONS` through the platform's AI gateway
      (`LagrangeAi.Gateway`), which holds the model's key and the monthly cap; the
      application never holds a provider key. `MyApp.Chat` keeps each
      conversation to its person and their hourly limit
      (`AI_VISITOR_MESSAGES_PER_HOUR`, `AI_ACCOUNT_MESSAGES_PER_HOUR`). The
      owner reads every conversation at `/owner/chats`. Tests answer from
      `LagrangeAi.Fake`: `script/1` the replies, `requests/0` what was sent.
      """
    end
  end
end
