defmodule Lagrange.Engine.Roles.OutputContract do
  @moduledoc """
  What a role asked for, stated once, and read back through the same statement.

  The keys are declared once and both sides are derived from them: `form/1`
  writes the prompt's scaffolding and `read/2` reads the reply against the same
  list, so a renamed key cannot make the prompt ask for what the parser refuses.
  A product's item output contract is the same pattern for a build URL.

  ## What it validates, and what it leaves alone

  Presence and emptiness of declared keys, refusing by name:
  `{:error, {:missing, "steps"}}`.

  ⚠️ What a missing key means is the role's to say: `read/2` refuses by name
  and the caller writes the operator's sentence.

  ⚠️ It does not repair, coerce, or default: a missing key is refused, and
  `Lagrange.Engine.Roles.Reask` is what asks again.
  """
  @moduledoc tier: :public

  alias Lagrange.Engine.Prompt.Fragment
  alias Lagrange.Engine.Roles.OutputContract.Key
  alias Lagrange.Engine.Roles.Reply

  @preamble "Reply with JSON only, no prose and no code fence, of the form:"

  # The words around the skeleton are `fragment.contract`; `@preamble` is
  # its shipped first line, which `PartialJson` and the transcript match. A
  # version that rewords it only shows the raw reply in the studio.
  #
  # ⚠️ The shipped rule's key-exemption and English sentences are
  # load-bearing (`agents/answer-in-the-language/S3`, `S6`).

  @type t :: %__MODULE__{keys: [Key.t()]}

  defstruct keys: []

  @doc """
  Builds a contract from `{name, shape}` pairs, or from `Key` structs.

  `shape` is the JSON fragment the model is shown for that key, verbatim --
  including its quotes -- because what the model is asked for is a matter of
  wording and not something worth generating from a type.
  """
  @spec new([Key.t() | {String.t(), String.t()} | keyword()]) :: t()
  def new(keys) do
    %__MODULE__{keys: Enum.map(keys, &Key.new/1)}
  end

  @doc "The one sentence every role's prompt says before its skeleton."
  @spec preamble() :: String.t()
  def preamble, do: @preamble

  @doc """
  The scaffolding the prompt carries: the preamble, the JSON skeleton, and the
  language rule.

  Continuation lines inside a key's shape are the shape's own -- a skeleton is
  read by a model, and the alignment is part of how it reads.

  ⚠️ The language rule is appended here rather than written into the four
  `method.md` files because which language a person is answered in is a fact
  about the request, not part of any role's method -- and because four copies
  of one sentence is four places for it to drift.
  """
  @spec form(
          t(),
          String.t() | atom() | nil,
          Lagrange.Engine.Profiles.Context.t() | nil,
          :text | :schema
        ) :: String.t()
  def form(contract, locale \\ nil, profiles \\ nil, reply \\ :text)

  def form(%__MODULE__{}, locale, profiles, :schema) do
    Fragment.render(
      "fragment.contract.schema",
      "text",
      %{person_language: person_language(locale, profiles)},
      profiles
    )
  end

  def form(%__MODULE__{keys: keys}, locale, profiles, :text) do
    body =
      keys
      |> Enum.map(fn %Key{name: name, shape: shape} -> ~s("#{name}": #{shape}) end)
      |> Enum.join(",\n ")

    Fragment.render(
      "fragment.contract",
      "text",
      %{keys: "{#{body}}", person_language: person_language(locale, profiles)},
      profiles
    )
  end

  @doc """
  The person's own language, stated as the default the request overrides
  (`agents/answer-in-the-language`/S7, S8).

  `locale` is what the run recorded at admission -- `"en"`, `"ru"` -- and a
  run with none (admitted without a person, or before a person had a
  language) is told nothing, on the product port's `language/1` terms:
  naming a language nobody chose would be the platform inventing a fact.

  ⚠️ **The precedence sentence is the requirement, not a courtesy.** Without
  it the stored language reads as an instruction and outweighs the request --
  a person writing Russian into an English interface is answered in English,
  which is the failure `agents/answer-in-the-language/S3` was written for.
  Shared with the design port's prompt so the two cannot state it
  differently.
  """
  @spec person_language(String.t() | atom() | nil, Lagrange.Engine.Profiles.Context.t() | nil) ::
          String.t()
  def person_language(locale, profiles \\ nil) do
    case language_name(locale) do
      nil ->
        ""

      name ->
        variables = %{language: name, product: Lagrange.Config.product_name()}
        "\n" <> Fragment.render("fragment.language", "text", variables, profiles)
    end
  end

  @doc "The English name of a locale a run records (`\"en\"`, `\"ru\"`), or `nil`."
  @spec language_name(String.t() | atom() | nil) :: String.t() | nil
  # ⚠️ Named here, not read from the accounts' locale list: a reference into
  # Accounts is an edge `DomainGraphBaselineTest` would have to admit.
  def language_name(locale) when locale in [:en, "en"], do: "English"
  def language_name(locale) when locale in [:ru, "ru"], do: "Russian"
  def language_name(_unknown), do: nil

  @doc """
  The JSON Schema a schema reply is held to (`agents/FR-281`): an object
  with every declared key a property described by its shape and typed as
  its shape opens (`Key.type/1`), the required keys required, a `non_empty:`
  key refused empty and any other key allowed `null`. It accepts every reply
  `read/2` accepts whose values have their shapes' types.

  The properties keep the declared order, which is the order a model writes
  them in, so a contract that declares `summary` first has it drawn first.
  """
  @spec json_schema(t()) :: map()
  def json_schema(%__MODULE__{keys: keys}) do
    %{
      "type" => "object",
      "properties" => Jason.OrderedObject.new(Enum.map(keys, &{&1.name, property(&1)})),
      "required" => for(%Key{required: true, name: name} <- keys, do: name)
    }
  end

  defp property(%Key{shape: shape} = key) do
    %{"description" => shape}
    |> Map.merge(typed(Key.type(key), key.non_empty))
  end

  defp typed(nil, false), do: %{}
  defp typed(nil, true), do: %{"not" => %{"enum" => [nil, "", [], %{}]}}
  defp typed(type, false), do: %{"type" => [type, "null"]}
  defp typed("array", true), do: %{"type" => "array", "minItems" => 1}
  defp typed("object", true), do: %{"type" => "object", "minProperties" => 1}
  defp typed("string", true), do: %{"type" => "string", "minLength" => 1}
  defp typed(type, true), do: %{"type" => type}

  @doc """
  Decodes `text` and holds it to the contract. A map is a reply the harness
  already decoded: a schema reply's structured output.

  Refuses `{:missing, name}` for a required key that is absent, and for one
  declared `non_empty:` whose value is an empty list, map or string. Anything
  the reply carries beyond the declared keys is kept: a role reads what it
  declared, and a model saying more than it was asked is not a failure.
  """
  @spec read(t(), String.t() | map()) ::
          {:ok, map()} | {:error, {:missing, String.t()}} | {:error, term()}
  def read(%__MODULE__{keys: keys}, text) when is_binary(text) do
    with {:ok, decoded} <- Reply.decode(text),
         :ok <- check(keys, decoded) do
      {:ok, decoded}
    end
  end

  def read(%__MODULE__{keys: keys}, decoded) when is_map(decoded) do
    with :ok <- check(keys, decoded), do: {:ok, decoded}
  end

  @doc "The declared key names, in the order the prompt states them."
  @spec names(t()) :: [String.t()]
  def names(%__MODULE__{keys: keys}), do: Enum.map(keys, & &1.name)

  # `Reply.decode/1` yields an object or refuses, so there is no other shape
  # to hold to a contract here.
  defp check(keys, decoded) do
    Enum.find_value(keys, :ok, fn %Key{} = key ->
      case Map.fetch(decoded, key.name) do
        :error when key.required -> {:error, {:missing, key.name}}
        :error -> nil
        {:ok, value} -> if blank?(value) and key.non_empty, do: {:error, {:missing, key.name}}
      end
    end)
  end

  defp blank?(value) when is_list(value) or is_map(value), do: Enum.empty?(value)
  defp blank?(value) when is_binary(value), do: String.trim(value) == ""
  defp blank?(nil), do: true
  defp blank?(_value), do: false
end
