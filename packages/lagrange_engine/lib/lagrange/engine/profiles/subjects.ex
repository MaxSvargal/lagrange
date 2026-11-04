defmodule Lagrange.Engine.Profiles.Subjects do
  @moduledoc """
  The closed list of subjects a profile layer may set (`agents/FR-275`). A
  layer for a subject not on it is refused at publish.

  Subjects follow one grammar, `role[.pass][.call]`, and a subject inherits
  from each of its prefixes (`chain/1`): `coder` < `coder.execute`,
  `planner` < `planner.settle` < `planner.settle.plan`, and a named
  method's root < the method (`<root>` < `<root>.<method>`).

    * each `Lagrange.Engine.Pipeline.stages/0` role, its calls (`plan`,
      `execute`) and, for the planner, its passes and their calls;
    * each model reader, `reader.<reading>`;
    * the product's named methods' root and each method under it
      (`Lagrange.Engine.PromptSource.method_subjects/0`);
    * the subjects each registered pipeline's roles declare,
      such as `capture.analyst`, `capture.scripts` and `capture.adapter`;
    * `image.generate`, the platform's image generation, which carries only
      the `image` field (`model-access/FR-036`);
    * the prompt subjects (`partial.<name>`, `fragment.<name>`,
      `tool.<name>`), which carry only the `prompt` field, read from
      `config :lagrange_engine, Lagrange.Engine.Profiles.Subjects, prompt_subjects:`.
  """
  @moduledoc tier: :public

  alias Lagrange.Engine.Pipeline
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Prompt

  @calls ~w(plan execute)
  @readers ~w(size progress conversation waiting)
  @images ~w(image.generate)

  @type subject :: String.t()
  @type kind :: :role | :item | :reader | :declared | :prompt | :image

  @doc "Every subject, roles first."
  @spec all() :: [subject()]
  def all,
    do:
      roles() ++
        readers() ++ items() ++ Pipelines.declared_subjects() ++ @images ++ prompt_subjects()

  @doc "The pipeline's subjects: each role, its passes and their calls."
  @spec roles() :: [subject()]
  def roles do
    Pipeline.stages()
    |> Enum.flat_map(fn stage ->
      role = Atom.to_string(stage.role)
      calls = Enum.map(@calls, &"#{role}.#{&1}")

      case stage.pass do
        nil -> [role | calls]
        pass -> [role | calls] ++ ["#{role}.#{pass}" | Enum.map(@calls, &"#{role}.#{pass}.#{&1}")]
      end
    end)
    |> Enum.uniq()
  end

  @doc "The model readers' subjects."
  @spec readers() :: [subject()]
  def readers, do: Enum.map(@readers, &"reader.#{&1}")

  @doc "The named methods' root and each method under it; `[]` when the product names none."
  @spec items() :: [subject()]
  def items do
    case Prompt.Subject.method_root() do
      nil -> []
      root -> [root | Prompt.Subject.named_methods()]
    end
  end

  @doc "The prompt-only subjects, from application configuration."
  @spec prompt_subjects() :: [subject()]
  def prompt_subjects do
    configured =
      :lagrange_engine
      |> Lagrange.Config.get_env(__MODULE__, [])
      |> Keyword.get(:prompt_subjects, [])

    Enum.uniq(configured ++ Prompt.Subject.prompt_only())
  end

  @doc "Whether `subject` is on the list."
  @spec valid?(term()) :: boolean()
  def valid?(subject) when is_binary(subject), do: subject in all()
  def valid?(_other), do: false

  @doc """
  What kind of subject this is: one a pipeline's role declares, else by its
  first segment.
  """
  @spec kind(subject()) :: kind()
  def kind(subject) do
    if subject in Pipelines.declared_subjects(), do: :declared, else: kind_of_segment(subject)
  end

  defp kind_of_segment(subject) do
    root = Prompt.Subject.method_root()

    case String.split(subject, ".", parts: 2) do
      [^root | _] -> :item
      ["reader" | _] -> :reader
      ["image" | _] -> :image
      [prefix | _] when prefix in ["partial", "fragment", "tool"] -> :prompt
      _role -> :role
    end
  end

  @doc """
  The subjects `subject` inherits from, itself last: each dotted prefix.
  A declared, prompt or image subject has no parent: its first segment alone is not
  a subject.
  """
  @spec chain(subject()) :: [subject()]
  def chain(subject) do
    case kind(subject) do
      kind when kind in [:declared, :prompt, :image] ->
        [subject]

      _inheriting ->
        parts = String.split(subject, ".")
        for n <- 1..length(parts), do: parts |> Enum.take(n) |> Enum.join(".")
    end
  end

  @doc "How deep in its chain a subject sits, 1 for a root."
  @spec depth(subject()) :: pos_integer()
  def depth(subject), do: subject |> chain() |> length()

  @doc """
  The subject a pipeline call launches as: `role[.pass].call`. A pass is
  named only for a role with several passes, so `coder.execute` but
  `planner.settle.plan`.
  """
  @spec for_call(atom(), atom() | nil, atom() | String.t()) :: subject()
  def for_call(role, pass, call) do
    base =
      if pass && "#{role}.#{pass}" in roles(),
        do: "#{role}.#{pass}",
        else: Atom.to_string(role)

    call = to_string(call)
    if "#{base}.#{call}" in roles(), do: "#{base}.#{call}", else: base
  end

  @doc "The subject an item running named method `method` launches as."
  @spec for_item(String.t() | nil) :: subject()
  def for_item(method) do
    root = Prompt.Subject.method_root()
    named = "#{root}.#{method}"
    if method && named in items(), do: named, else: root
  end

  @doc """
  The `{role, pass}` a pipeline subject names, `nil` for its pass when it
  names none, or `nil` for any other subject.
  """
  @spec step(subject()) :: {atom(), atom() | nil} | nil
  def step(subject) do
    case role(subject) do
      nil ->
        nil

      role ->
        named = subject |> String.split(".") |> Enum.at(1)
        {role, Enum.find(Lagrange.Engine.Pass.values(), &(Atom.to_string(&1) == named))}
    end
  end

  @doc "The role at the root of a pipeline subject, or `nil` for any other."
  @spec role(subject()) :: atom() | nil
  def role(subject) do
    root = subject |> String.split(".") |> hd()
    Enum.find(Lagrange.Engine.Role.values(), &(Atom.to_string(&1) == root))
  end
end
