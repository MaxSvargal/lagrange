defmodule MyApp.Content.ChatConversation do
  @moduledoc """
  A chat conversation, the person's who had it: their account, or their
  visit until they sign in.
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
              Ash.Query.filter(
                query,
                user_id == ^user or (is_nil(user_id) and visitor_id == ^visitor)
              )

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
