defmodule Lagrange.Engine.Run.Validations.NotASuccess do
  @moduledoc """
  Refuses `:ok` as a cause for `:fail`.

  A validation rather than a narrower type: `Ash.Type.Enum` has no `one_of`, and
  a second enum would restate fourteen of the fifteen causes beside the fifteen.
  The refusal also says what the caller needs: a run that ended well is
  `:complete`, so `:fail` with `:ok` is the wrong action, not the wrong cause.

  ⚠️ The refusal comes at validation time, not cast time: both are `Ash.Error.Invalid`
  naming `terminal_cause`, which is what every call site matches on.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  @impl true
  def init(opts), do: {:ok, opts}

  @impl true
  def validate(changeset, _opts, _context) do
    case Ash.Changeset.get_argument(changeset, :terminal_cause) do
      :ok ->
        {:error,
         field: :terminal_cause,
         message:
           "success is not a way to fail: a run that ended well is completed, not failed " <>
             "with :ok"}

      _other ->
        :ok
    end
  end
end
