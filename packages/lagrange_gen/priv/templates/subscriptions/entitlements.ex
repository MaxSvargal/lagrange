defmodule MyApp.Billing.Entitlements do
  @moduledoc """
  What the subscriber's plan allows, asked by
  `MyApp.Accounts.Checks.Entitled` and `MyApp.Accounts.Changes.Within`. A
  refusal names the plan that allows it and where to get it.
  """

  alias MyApp.Accounts.Refusal
  alias MyApp.Billing.{Plans, Subscriptions}

  def check(subscriber, operation) do
    if Plans.grants?(Subscriptions.plan(subscriber), operation),
      do: :ok,
      else: {:refused, outside(subscriber, operation)}
  end

  def limit(subscriber, key) do
    plan = Subscriptions.plan(subscriber)
    {Plans.limit(plan, key), plan}
  end

  @doc "`:ok` when the plan has room for one more `key` beside `count`, else `{:refused, refusal}`."
  def room(subscriber, key, count) do
    case limit(subscriber, key) do
      {limit, plan} when is_integer(limit) and count >= limit ->
        {:refused, over_limit(subscriber, key, limit, plan)}

      _room ->
        :ok
    end
  end

  def over_limit(subscriber, key, limit, plan) do
    said = "The #{Plans.title(plan)} plan allows #{limit} #{noun(key)}."
    former = lapsed(subscriber)

    cond do
      former && (Plans.limit(former, key) || limit + 1) > limit ->
        refusal(
          said <> " Renew your #{Plans.title(former)} subscription at /billing to add more.",
          "/billing"
        )

      roomier = Plans.roomier(key, limit) ->
        refusal(
          said <>
            " The #{Plans.title(roomier)} plan allows #{allows(roomier, key)}: upgrade at /pricing.",
          "/pricing"
        )

      true ->
        refusal(said, nil)
    end
  end

  defp outside(subscriber, operation) do
    action = operation |> to_string() |> String.replace("_", " ") |> String.capitalize()
    former = lapsed(subscriber)

    cond do
      former && Plans.grants?(former, operation) ->
        refusal(
          "#{action} needs your #{Plans.title(former)} subscription. Renew it at /billing.",
          "/billing"
        )

      plan = Plans.granting(operation) ->
        refusal(
          "#{action} is part of the #{Plans.title(plan)} plan. Subscribe at /pricing.",
          "/pricing"
        )

      true ->
        refusal("#{action} is not part of your plan.", nil)
    end
  end

  defp lapsed(subscriber) do
    case Subscriptions.current(subscriber) do
      %{state: :lapsed, plan: name} -> Plans.get(name)
      _not_lapsed -> nil
    end
  end

  defp allows(plan, key) do
    case Plans.limit(plan, key) do
      nil -> "any number of #{noun(key)}"
      limit -> "#{limit} #{noun(key)}"
    end
  end

  defp noun("members"), do: "members"

  defp noun(entity) do
    word = entity |> Macro.underscore() |> String.replace("_", " ")
    if String.ends_with?(word, "s"), do: word, else: word <> "s"
  end

  defp refusal(explain, link), do: Refusal.exception(explain: explain, link: link)
end
