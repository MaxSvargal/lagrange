defmodule MyApp.Billing.Plans do
  @moduledoc """
  The plans this application sells, from its plan file.
  A plan without a price is free and applies to every subscriber without
  a paid one. With no plans at all, everything is allowed.
  """

  @path Path.expand("../../../.lagrange/plan.json", __DIR__)
  @external_resource @path

  @plan (case File.read(@path) do
           {:ok, json} -> Jason.decode!(json)
           {:error, _missing} -> %{}
         end)

  @plans Map.get(@plan, "plans") || []
  @managers for {role, grants} <- Map.get(@plan, "roles") || %{},
                grants == "*" or "manage_billing" in List.wrap(grants),
                do: role
  @free (cond do
           @plans == [] ->
             %{"name" => "free", "title" => "Free", "grants" => "*", "limits" => %{}}

           plan = Enum.find(@plans, &(not (is_integer(&1["price"]) and &1["price"] > 0))) ->
             plan

           true ->
             %{"name" => "none", "title" => "No plan", "grants" => [], "limits" => %{}}
         end)

  def all, do: @plans

  def get(name), do: Enum.find(@plans, &(&1["name"] == name))

  def free, do: @free

  def paid?(%{"price" => price}) when is_integer(price), do: price > 0
  def paid?(_plan), do: false

  def title(plan), do: plan["title"] || String.capitalize(to_string(plan["name"]))
  def currency(plan), do: plan["currency"] || "USD"
  def interval(plan), do: plan["interval"] || "month"
  def per_member?(plan), do: plan["per"] == "member"

  def trial_days(%{"trial_days" => days}) when is_integer(days) and days > 0, do: days
  def trial_days(_plan), do: 0

  @doc "What `plan` costs a period for `seats` members."
  def price(plan, seats),
    do: PaymentProviders.Proration.amount(plan["price"] || 0, seats, per_member?(plan))

  def grants?(plan, operation) do
    case plan["grants"] do
      "*" -> true
      grants -> to_string(operation) in List.wrap(grants)
    end
  end

  @doc "The most rows of `key` (an entity, or `members`) `plan` allows, or nil."
  def limit(plan, key) do
    case get_in(plan, ["limits", key]) do
      limit when is_integer(limit) -> limit
      _unlimited -> nil
    end
  end

  @doc "The cheapest paid plan that grants `operation`."
  def granting(operation), do: cheapest(&grants?(&1, operation))

  @doc "The cheapest paid plan that allows more than `count` of `key`."
  def roomier(key, count), do: cheapest(&(limit(&1, key) == nil or limit(&1, key) > count))

  defp cheapest(fit) do
    @plans
    |> Enum.filter(&(paid?(&1) and fit.(&1)))
    |> Enum.min_by(& &1["price"], fn -> nil end)
  end

  @doc "Whether `role` may subscribe, change plan or cancel (design D9)."
  def manager?(role), do: role == "owner" or role in @managers
end
