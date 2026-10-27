defmodule Lagrange.Resource.TenantIsolation do
  @moduledoc """
  Reads what a resource's policies actually do about the tenant, so
  `Lagrange.Resource.Verifiers.TenantIsolation` can grade the declaration against
  it rather than against a naming convention.

  `classify/1` returns one of:

  | Answer | Meaning |
  |---|---|
  | `{:recognised, findings}` | isolation in the spelling this umbrella uses |
  | `{:other_spelling, findings}` | a tenant comparison, spelled some other way |
  | `{:unreadable, findings}` | something that mentions the tenant and cannot be read here |
  | `:none` | nothing in the policies concerns the tenant |

  "Could not read this" is never treated as "fine": the middle two answers are
  named, and a person decides.

  The recognised spelling, with either side holding the ref, also through a
  relationship (`run.tenant_id`) or as `tenant_ref`:

      authorize_if expr(tenant_id == ^context(:tenant_id))

  A check module that exports `isolates_on/0` is recognised too, on a resource
  carrying the attribute it names (`agents/FR-430`). The check states that it
  filters that attribute to the actor's and fails closed for an actor without
  one.

  The policy's `condition` is not graded: isolating on `:read` only counts as
  isolation.
  """
  @moduledoc tier: :internal

  @typedoc "One thing found in a resource's policies that concerns the tenant."
  @type finding :: %{
          kind: :recognised | :other_spelling | :unreadable,
          form: String.t(),
          path: [atom()]
        }

  @typedoc "What a resource's policies say about the tenant."
  @type classification ::
          {:recognised, [finding()]}
          | {:other_spelling, [finding()]}
          | {:unreadable, [finding()]}
          | :none

  # The row's tenant column, under either name, and the context key the
  # caller's scope supplies.
  @tenant_attributes [:tenant_id, :tenant_ref]
  @tenant_attribute :tenant_id

  @doc """
  What this resource's policies do about the tenant.

  Takes a resource module or a Spark DSL state, so the verifier and a test can
  ask the same question of the same code.
  """
  @spec classify(module() | map()) :: classification()
  def classify(resource_or_dsl) do
    findings =
      resource_or_dsl
      |> checks()
      |> Enum.flat_map(&finding(&1, resource_or_dsl))
      |> Enum.uniq()

    cond do
      recognised = pick(findings, :recognised) -> {:recognised, recognised}
      other = pick(findings, :other_spelling) -> {:other_spelling, other}
      unreadable = pick(findings, :unreadable) -> {:unreadable, unreadable}
      true -> :none
    end
  end

  @doc """
  One line naming the resource and what was found in it.

  The verifier shows it to a person for the answers it will not decide, so it
  names the form found and, where useful, the form expected.
  """
  @spec describe(module() | map()) :: String.t()
  def describe(resource_or_dsl) do
    name = inspect(module(resource_or_dsl))

    case classify(resource_or_dsl) do
      {:recognised, findings} ->
        "#{name} isolates on the tenant: #{forms(findings)}"

      {:other_spelling, findings} ->
        "#{name} compares against the tenant in a spelling this umbrella does not use: " <>
          "#{forms(findings)}. The recognised spelling is `tenant_id == ^context(:tenant_id)`. " <>
          "Neither passed nor failed -- which spelling is correct is not decided here."

      {:unreadable, findings} ->
        "#{name} carries something that concerns the tenant and cannot be read at compile " <>
          "time: #{forms(findings)}. Neither passed nor failed -- a person decides."

      :none ->
        "#{name} has no policy that concerns the tenant"
    end
  end

  @doc "The module a classification is about, from a module or a DSL state."
  @spec module(module() | map()) :: module()
  def module(dsl) when is_map(dsl), do: Spark.Dsl.Verifier.get_persisted(dsl, :module)
  def module(resource) when is_atom(resource), do: resource

  defp pick(findings, kind) do
    case Enum.filter(findings, &(&1.kind == kind)) do
      [] -> nil
      found -> found
    end
  end

  defp forms(findings), do: findings |> Enum.map_join(", ", &"`#{&1.form}`")

  defp checks(resource_or_dsl) do
    resource_or_dsl
    |> Ash.Policy.Info.policies()
    |> Enum.flat_map(fn policy -> policy.policies || [] end)
  rescue
    # A resource with no authorizer has no policies: `:none`, and the
    # verifier decides what that means.
    _ -> []
  end

  defp finding(%{check_module: Ash.Policy.Check.Expression, check_opts: opts}, _resource) do
    opts |> Keyword.get(:expr) |> expression_findings()
  end

  defp finding(%{check_module: module}, resource_or_dsl) do
    cond do
      built_in?(module) ->
        []

      attribute = isolating_attribute(module, resource_or_dsl) ->
        [%{kind: :recognised, form: "#{attribute} == ^actor(:#{attribute})", path: []}]

      true ->
        [%{kind: :unreadable, form: inspect(module), path: []}]
    end
  end

  defp finding(_check, _resource), do: []

  defp isolating_attribute(module, resource_or_dsl) do
    with true <- Code.ensure_loaded?(module),
         true <- function_exported?(module, :isolates_on, 0),
         attribute when is_atom(attribute) <- module.isolates_on(),
         %{} <- Ash.Resource.Info.attribute(resource_or_dsl, attribute) do
      attribute
    else
      _ -> nil
    end
  end

  # Ash's own checks are known and none isolates on a tenant. Any other check
  # module is opaque, so it is named rather than assumed either way.
  defp built_in?(module) do
    module |> Atom.to_string() |> String.starts_with?("Elixir.Ash.")
  end

  defp expression_findings(%Ash.Query.BooleanExpression{left: left, right: right}) do
    expression_findings(left) ++ expression_findings(right)
  end

  defp expression_findings(%Ash.Query.Not{expression: expression}) do
    expression_findings(expression)
  end

  defp expression_findings(%Ash.Query.Call{name: :==, args: [left, right]}) do
    comparison(left, right) || comparison(right, left) ||
      unreadable_if_tenant(%{args: [left, right]})
  end

  defp expression_findings(%Ash.Query.Call{args: args} = call) do
    case Enum.flat_map(args, &expression_findings/1) do
      [] -> unreadable_if_tenant(call)
      found -> found
    end
  end

  defp expression_findings(_other), do: []

  defp comparison(%Ash.Query.Ref{attribute: attribute, relationship_path: path}, source) do
    with name when name in @tenant_attributes <- attribute_name(attribute),
         {kind, spelling} <- source_spelling(source) do
      [%{kind: kind, form: "#{ref_form(path, name)} == ^#{spelling}", path: path}]
    else
      _ -> nil
    end
  end

  defp comparison(_left, _right), do: nil

  defp source_spelling({:_context, @tenant_attribute}), do: {:recognised, "context(:tenant_id)"}
  defp source_spelling({:_context, [@tenant_attribute]}), do: {:recognised, "context(:tenant_id)"}
  defp source_spelling({:_actor, @tenant_attribute}), do: {:other_spelling, "actor(:tenant_id)"}
  defp source_spelling({:_actor, [@tenant_attribute]}), do: {:other_spelling, "actor(:tenant_id)"}
  defp source_spelling(_other), do: nil

  defp attribute_name(%{name: name}), do: name
  defp attribute_name(name) when is_atom(name), do: name
  defp attribute_name(_other), do: nil

  defp ref_form(path, name), do: Enum.join(path ++ [name], ".")

  # An expression naming the tenant in an unrecognised shape: about the
  # tenant, but what it does cannot be established here.
  defp unreadable_if_tenant(expression) do
    form = inspect(expression)

    if Enum.any?(@tenant_attributes, &String.contains?(form, Atom.to_string(&1))) do
      [%{kind: :unreadable, form: form, path: []}]
    else
      []
    end
  end
end
