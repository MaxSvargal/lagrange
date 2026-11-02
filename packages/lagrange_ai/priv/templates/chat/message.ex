defmodule MyApp.Content.ChatMessage do
  @moduledoc """
  One message of a chat conversation: the person's, the model's, or a
  notice. A model's message may carry proposals that wait for the
  person to confirm them.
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
