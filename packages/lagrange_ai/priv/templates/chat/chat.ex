defmodule MyApp.Chat do
  @moduledoc """
  The chat: each conversation is the person's who had
  it, a message past their hourly limit is never sent, and the reply is
  written by the model through the platform's gateway. With
  `MyApp.Assistant` present, the model also gets its tools and passages.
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

  def messages(conversation),
    do: Ash.load!(conversation, :messages, reuse_values?: false).messages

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
        Ash.create!(ChatConversation, %{visitor_id: visitor_id(person), user_id: user_id(person)},
          action: :start
        )

    Ash.create!(ChatMessage, %{conversation_id: conversation.id, role: :user, content: text},
      action: :add
    )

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
      run_tool: fn name, input ->
        assistant(:run, [person, name, input], {:error, "No tools."})
      end,
      on_text: on_text
    ]

    with {:ok, %{text: text, proposals: proposals}} <-
           LagrangeAi.Chat.turn(history(messages), opts) do
      {:ok,
       Ash.create!(
         ChatMessage,
         %{
           conversation_id: conversation.id,
           role: :assistant,
           content: text,
           proposals: proposals
         },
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
    |> Enum.filter(
      &(&1.role in [:user, :assistant] and is_binary(&1.content) and &1.content != "")
    )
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
