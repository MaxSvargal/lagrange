defmodule MyApp.Notes do
  @moduledoc "MyApp's notes: what a person writes and the starter summarizes."
  use Ash.Domain

  resources do
    resource MyApp.Notes.Note do
      define(:create_note, action: :create, args: [:body])
      define(:list_notes, action: :read)
    end
  end
end
