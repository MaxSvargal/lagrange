if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.LagrangeAi.Install.Chat do
    use Boundary, classify_to: LagrangeAi
    @example "mix lagrange_ai.install.chat"
    @moduledoc """
    Adds a chat at `/chat` that answers from the owner's instructions
    (`design/FR-342`): the `ChatConversation` and `ChatMessage` resources in
    `<App>.Content`, `<App>.Chat`, the streaming `ChatLive`, the owner's
    `/owner/chats` page, the per-person limits and their tests on
    `LagrangeAi.Fake`.

    ```bash
    #{@example}
    ```
    """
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

      spell = &LagrangeApp.Naming.spell(&1, inspect(prefix), to_string(LagrangeGen.app(igniter)))
      conversation = LagrangeGen.resource(igniter, ChatConversation)
      message = LagrangeGen.resource(igniter, ChatMessage)

      igniter
      |> Igniter.compose_task("lagrange_gen.gen.backend", [])
      |> LagrangeGen.create_module(conversation, spell.(conversation()))
      |> LagrangeGen.create_module(message, spell.(message()))
      |> Ash.Domain.Igniter.add_resource_reference(LagrangeGen.domain(igniter), conversation)
      |> Ash.Domain.Igniter.add_resource_reference(LagrangeGen.domain(igniter), message)
      |> LagrangeGen.create_module(Module.concat(prefix, Chat), spell.(chat()))
      |> LagrangeGen.create_module(Module.concat(web_module, ChatLive), spell.(live(who?)))
      |> LagrangeGen.create_module(
        Module.concat(web_module, ChatsController),
        spell.(chats_controller())
      )
      |> LagrangeGen.create_module(Module.concat(web_module, ChatsHTML), spell.(chats_html()))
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
      |> LagrangeGen.create_module(Module.concat(web_module, ChatTest), spell.(test()), :test)
    end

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

    defp conversation do
      ~S'''
      defmodule MyApp.Content.ChatConversation do
        @moduledoc """
        A chat conversation, the person's who had it: their account, or their
        visit until they sign in (`design/FR-342`).
        """

        use Ash.Resource,
          otp_app: :my_app,
          domain: MyApp.Content,
          data_layer: AshPostgres.DataLayer

        require Ash.Query

        postgres do
          table "chat_conversations"
          repo MyApp.Repo
        end

        actions do
          defaults [:read, :destroy]

          create :start do
            description "Starts a conversation for a visitor or an account."
            accept [:visitor_id, :user_id]
          end

          update :adopt do
            description "Gives a visitor's conversation to the account they signed in to."
            accept [:user_id]
          end

          read :for_person do
            description "The person's conversations, newest first."
            argument :visitor_id, :string
            argument :user_id, :string

            prepare fn query, _context ->
              user = Ash.Query.get_argument(query, :user_id)
              visitor = Ash.Query.get_argument(query, :visitor_id)

              query =
                cond do
                  is_binary(user) and is_binary(visitor) ->
                    Ash.Query.filter(query, user_id == ^user or (is_nil(user_id) and visitor_id == ^visitor))

                  is_binary(user) ->
                    Ash.Query.filter(query, user_id == ^user)

                  is_binary(visitor) ->
                    Ash.Query.filter(query, is_nil(user_id) and visitor_id == ^visitor)

                  true ->
                    Ash.Query.filter(query, false)
                end

              Ash.Query.sort(query, inserted_at: :desc)
            end
          end

          read :newest_first do
            description "Every conversation with its messages, for the owner."
            prepare build(sort: [inserted_at: :desc], load: [:messages])
          end
        end

        attributes do
          uuid_primary_key :id
          attribute :visitor_id, :string, public?: true
          attribute :user_id, :string, public?: true
          create_timestamp :inserted_at
          update_timestamp :updated_at
        end

        relationships do
          has_many :messages, MyApp.Content.ChatMessage do
            destination_attribute :conversation_id
            sort inserted_at: :asc
          end
        end
      end
      '''
    end

    defp message do
      ~S'''
      defmodule MyApp.Content.ChatMessage do
        @moduledoc """
        One message of a chat conversation: the person's, the model's, or a
        notice. A model's message may carry proposals that wait for the
        person to confirm them (`design/FR-343`).
        """

        use Ash.Resource,
          otp_app: :my_app,
          domain: MyApp.Content,
          data_layer: AshPostgres.DataLayer

        postgres do
          table "chat_messages"
          repo MyApp.Repo

          references do
            reference :conversation, on_delete: :delete
          end
        end

        actions do
          defaults [:read, :destroy]

          create :add do
            description "Adds a message to a conversation."
            accept [:conversation_id, :role, :content, :proposals]
          end

          update :settle do
            description "Records that the person confirmed or cancelled the message's proposals."
            accept [:settled]
          end
        end

        attributes do
          uuid_primary_key :id

          attribute :role, :atom do
            allow_nil? false
            public? true
            constraints one_of: [:user, :assistant, :notice]
          end

          attribute :content, :string, public?: true, constraints: [trim?: false]
          attribute :proposals, {:array, :map}, public?: true, default: []

          attribute :settled, :atom do
            public? true
            constraints one_of: [:confirmed, :cancelled]
          end

          create_timestamp :inserted_at
        end

        relationships do
          belongs_to :conversation, MyApp.Content.ChatConversation do
            allow_nil? false
            public? true
            attribute_public? true
          end
        end
      end
      '''
    end

    defp chat do
      ~S'''
      defmodule MyApp.Chat do
        @moduledoc """
        The chat (`design/FR-342`): each conversation is the person's who had
        it, a message past their hourly limit is never sent, and the reply is
        written by the model through the platform's gateway. With
        `MyApp.Assistant` present, the model also gets its tools and passages
        (`design/FR-343`).
        """

        alias MyApp.Content.{ChatConversation, ChatMessage}

        @assistant MyApp.Assistant
        @window 3600
        @kept 40

        @doc "The person's latest conversation, or `nil`."
        def conversation(person) do
          ChatConversation
          |> Ash.Query.for_read(:for_person, %{visitor_id: visitor_id(person), user_id: user_id(person)})
          |> Ash.Query.limit(1)
          |> Ash.read_one!()
          |> adopted(person)
        end

        @doc "Every conversation, newest first, for the owner."
        def conversations, do: Ash.read!(ChatConversation, action: :newest_first)

        @doc "The conversation's messages, oldest first."
        def messages(nil), do: []
        def messages(conversation), do: Ash.load!(conversation, :messages, reuse_values?: false).messages

        @doc "Counts a message toward the person's hourly limit, or says when they may write again."
        def admit(person) do
          case user_id(person) do
            nil ->
              LagrangeAi.Limiter.hit(
                {:visitor, visitor_id(person)},
                LagrangeAi.Limiter.setting("AI_VISITOR_MESSAGES_PER_HOUR", 20),
                @window
              )

            user ->
              LagrangeAi.Limiter.hit(
                {:account, user},
                LagrangeAi.Limiter.setting("AI_ACCOUNT_MESSAGES_PER_HOUR", 100),
                @window
              )
          end
        end

        @doc "Saves the person's message, starting their conversation if they have none."
        def say(conversation, person, text) do
          conversation =
            conversation ||
              Ash.create!(ChatConversation, %{visitor_id: visitor_id(person), user_id: user_id(person)}, action: :start)

          Ash.create!(ChatMessage, %{conversation_id: conversation.id, role: :user, content: text}, action: :add)
          conversation
        end

        @doc """
        Asks the model to answer the conversation, calling `on_text` as the
        reply streams, and saves the reply.
        """
        def answer(conversation, person, on_text) do
          messages = messages(conversation)
          question = messages |> Enum.filter(&(&1.role == :user)) |> List.last()

          opts = [
            system: system(person, question && question.content),
            model: System.get_env("AI_MODEL"),
            tools: assistant(:tools, [person], []),
            run_tool: fn name, input -> assistant(:run, [person, name, input], {:error, "No tools."}) end,
            on_text: on_text
          ]

          with {:ok, %{text: text, proposals: proposals}} <- LagrangeAi.Chat.turn(history(messages), opts) do
            {:ok,
             Ash.create!(
               ChatMessage,
               %{conversation_id: conversation.id, role: :assistant, content: text, proposals: proposals},
               action: :add
             )}
          end
        end

        @doc "Runs the message's proposals as the person, or cancels them."
        def settle(conversation, person, message_id, decision) do
          case Enum.find(messages(conversation), &(&1.id == message_id and is_nil(&1.settled))) do
            nil ->
              {:error, :not_found}

            message when decision == :confirmed ->
              refusals =
                Enum.flat_map(message.proposals, fn proposal ->
                  case assistant(:confirm, [person, proposal], {:refused, ["Nothing to confirm."]}) do
                    :ok -> []
                    {:refused, sentences} -> sentences
                  end
                end)

              Ash.update!(message, %{settled: :confirmed}, action: :settle)
              if refusals == [], do: :ok, else: {:refused, Enum.uniq(refusals)}

            message ->
              Ash.update!(message, %{settled: :cancelled}, action: :settle)
              :ok
          end
        end

        defp history(messages) do
          messages
          |> Enum.filter(&(&1.role in [:user, :assistant] and is_binary(&1.content) and &1.content != ""))
          |> Enum.take(-@kept)
          |> Enum.map(&%{"role" => Atom.to_string(&1.role), "content" => &1.content})
        end

        defp system(person, question) do
          instructions =
            System.get_env("AI_INSTRUCTIONS") ||
              "You are the assistant on this website. Answer briefly and kindly."

          passages = assistant(:passages, [person, question], [])

          if passages == [],
            do: instructions,
            else:
              instructions <>
                "\n\nPassages from this application's records the person may read:\n" <>
                Enum.map_join(passages, "\n", &("- " <> &1))
        end

        defp assistant(function, args, default) do
          if Code.ensure_loaded?(@assistant) and function_exported?(@assistant, function, length(args)),
            do: apply(@assistant, function, args),
            else: default
        end

        defp adopted(%{user_id: nil} = conversation, person) do
          case user_id(person) do
            nil -> conversation
            user -> Ash.update!(conversation, %{user_id: user}, action: :adopt)
          end
        end

        defp adopted(conversation, _person), do: conversation

        defp visitor_id(person), do: Map.get(person, :visitor_id)

        defp user_id(person) do
          case Map.get(person, :user) do
            %{id: id} -> to_string(id)
            _visitor -> nil
          end
        end
      end
      '''
    end

    defp live(who?) do
      person =
        if who?,
          do: "MyAppWeb.Who.from_session(session)",
          else: ~S|%{visitor_id: session["visitor_id"], user: nil, organization_id: nil}|

      String.replace(
        ~S'''
        defmodule MyAppWeb.ChatLive do
          @moduledoc """
          The chat (`design/FR-342`): the person's conversation, the reply as
          it streams, and a notice when they must wait or may retry.
          """
          use MyAppWeb, :live_view

          alias MyApp.Chat

          @impl true
          def mount(_params, session, socket) do
            person = PERSON
            conversation = Chat.conversation(person)

            {:ok,
             assign(socket,
               person: person,
               conversation: conversation,
               messages: Chat.messages(conversation),
               pending: [],
               streaming: nil,
               notice: nil,
               retry?: false,
               refusals: []
             )}
          end

          @impl true
          def handle_event("send", %{"message" => text}, socket) when is_binary(text) do
            text = String.trim(text)

            cond do
              text == "" or socket.assigns.streaming != nil ->
                {:noreply, socket}

              true ->
                case Chat.admit(socket.assigns.person) do
                  :ok ->
                    conversation = Chat.say(socket.assigns.conversation, socket.assigns.person, text)

                    socket
                    |> assign(conversation: conversation, messages: Chat.messages(conversation), pending: [])
                    |> answer()

                  {:error, at} ->
                    {:noreply,
                     assign(socket,
                       pending: [%{role: :user, content: text}],
                       notice: limited(at),
                       retry?: false
                     )}
                end
            end
          end

          def handle_event("send", _params, socket), do: {:noreply, socket}

          def handle_event("retry", _params, %{assigns: %{retry?: true, streaming: nil, conversation: %{}}} = socket) do
            case Chat.admit(socket.assigns.person) do
              :ok -> answer(socket)
              {:error, at} -> {:noreply, assign(socket, notice: limited(at), retry?: false)}
            end
          end

          def handle_event("retry", _params, socket), do: {:noreply, socket}

          def handle_event(decision, %{"id" => id}, socket) when decision in ["confirm", "cancel"] do
            outcome =
              Chat.settle(
                socket.assigns.conversation,
                socket.assigns.person,
                id,
                if(decision == "confirm", do: :confirmed, else: :cancelled)
              )

            refusals =
              case outcome do
                {:refused, sentences} -> sentences
                _done -> []
              end

            {:noreply,
             assign(socket, messages: Chat.messages(socket.assigns.conversation), refusals: refusals)}
          end

          @impl true
          def handle_info({:chat_text, text}, socket) do
            {:noreply, assign(socket, streaming: (socket.assigns.streaming || "") <> text)}
          end

          @impl true
          def handle_async(:reply, {:ok, {:ok, _message}}, socket) do
            {:noreply,
             assign(socket, messages: Chat.messages(socket.assigns.conversation), streaming: nil)}
          end

          def handle_async(:reply, {:ok, {:error, {:cap_reached, at}}}, socket) do
            {:noreply,
             assign(socket,
               streaming: nil,
               notice: "The chat has used this month's allowance. " <> again(at),
               retry?: false
             )}
          end

          def handle_async(:reply, _failed, socket) do
            {:noreply,
             assign(socket,
               streaming: nil,
               notice: "The reply could not be written. Your message is saved.",
               retry?: true
             )}
          end

          defp answer(socket) do
            live = self()
            conversation = socket.assigns.conversation
            person = socket.assigns.person

            {:noreply,
             socket
             |> assign(streaming: "", notice: nil, retry?: false, refusals: [])
             |> start_async(:reply, fn ->
               Chat.answer(conversation, person, &send(live, {:chat_text, &1}))
             end)}
          end

          defp limited(at), do: "You have sent the most messages an hour allows. " <> again(at)

          defp again(at), do: "You can write again at " <> Calendar.strftime(at, "%H:%M UTC") <> "."

          @impl true
          def render(assigns) do
            ~H"""
            <main class="chat">
              <h1>Chat</h1>
              <ol class="chat-messages">
                <li :for={message <- @messages ++ @pending} data-chat="message" data-role={message.role}>
                  <p>{message.content}</p>
                  <ul :if={Map.get(message, :proposals, []) != []} class="chat-proposals">
                    <li :for={proposal <- message.proposals} data-chat="proposal">
                      {proposal["summary"]}
                    </li>
                  </ul>
                  <div :if={Map.get(message, :proposals, []) != [] and is_nil(message.settled)} class="chat-decision">
                    <button type="button" phx-click="confirm" phx-value-id={message.id}>Confirm</button>
                    <button type="button" phx-click="cancel" phx-value-id={message.id}>Cancel</button>
                  </div>
                  <p :if={Map.get(message, :settled) == :confirmed}>Confirmed.</p>
                  <p :if={Map.get(message, :settled) == :cancelled}>Cancelled.</p>
                </li>
                <li :if={@streaming} data-chat="message" data-role="assistant" aria-busy="true">
                  <p>{@streaming}</p>
                </li>
                <li :if={@notice} data-chat="message" data-role="notice">
                  <p>{@notice}</p>
                  <button :if={@retry?} type="button" phx-click="retry">Retry</button>
                </li>
                <li :for={sentence <- @refusals} data-chat="message" data-role="notice">
                  <p>{sentence}</p>
                </li>
              </ol>
              <form id="chat-form" phx-submit="send">
                <label for="chat-message">Message</label>
                <textarea id="chat-message" name="message" required></textarea>
                <button type="submit">Send</button>
              </form>
            </main>
            """
          end
        end
        ''',
        "PERSON",
        person
      )
    end

    defp chats_controller do
      ~S'''
      defmodule MyAppWeb.ChatsController do
        use MyAppWeb, :controller

        def index(conn, _params), do: render(conn, :index, conversations: MyApp.Chat.conversations())
      end
      '''
    end

    defp chats_html do
      ~S'''
      defmodule MyAppWeb.ChatsHTML do
        use MyAppWeb, :html

        def index(assigns) do
          ~H"""
          <main>
            <h1>Chats</h1>
            <p :if={@conversations == []}>No one has written in the chat yet.</p>
            <article :for={conversation <- @conversations} data-chat="conversation">
              <h2>
                {if conversation.user_id, do: "An account", else: "A visitor"},
                {Calendar.strftime(conversation.inserted_at, "%Y-%m-%d %H:%M UTC")}
              </h2>
              <p :for={message <- conversation.messages} data-role={message.role}>
                {message.content}
              </p>
            </article>
          </main>
          """
        end
      end
      '''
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

    defp test do
      ~S'''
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
          |> assert_has("[data-chat=message][data-role=assistant]", text: "We bake every morning.", timeout: 5_000)

          assert [%{"system" => "Answer about the bakery.", "stream" => true}] = LagrangeAi.Fake.requests()
        end

        test "a message past the hourly limit says when to write again and is not sent" do
          System.put_env("AI_VISITOR_MESSAGES_PER_HOUR", "1")
          on_exit(fn -> System.delete_env("AI_VISITOR_MESSAGES_PER_HOUR") end)

          Phoenix.ConnTest.build_conn()
          |> visit("/chat")
          |> say("one")
          |> assert_has("[data-chat=message][data-role=assistant]", text: "OK.", timeout: 5_000)
          |> say("two")
          |> assert_has("[data-chat=message][data-role=notice]", text: "You can write again at", timeout: 5_000)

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

          assert Phoenix.ConnTest.build_conn() |> Phoenix.ConnTest.dispatch(MyAppWeb.Endpoint, :get, "/owner/chats", nil) |> Map.get(:status) == 401
        end
      end
      '''
    end
  end
end
