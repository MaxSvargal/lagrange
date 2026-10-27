defimpl AshAuthentication.Strategy, for: Lagrange.Passkeys.Strategy do
  alias Lagrange.Passkeys.Strategy.Plug, as: PasskeyPlug

  def name(strategy), do: strategy.name

  def phases(_strategy), do: [:options, :sign_in]

  def actions(_strategy), do: [:sign_in]

  def method_for_phase(_strategy, :options), do: :get
  def method_for_phase(_strategy, :sign_in), do: :post

  def routes(strategy) do
    subject_name = AshAuthentication.Info.authentication_subject_name!(strategy.resource)

    for phase <- phases(strategy) do
      {"/" <> Path.join([to_string(subject_name), to_string(strategy.name), to_string(phase)]),
       phase}
    end
  end

  def plug(strategy, :options, conn), do: PasskeyPlug.options(conn, strategy)
  def plug(strategy, :sign_in, conn), do: PasskeyPlug.sign_in(conn, strategy)

  def action(strategy, :sign_in, params, options),
    do: PasskeyPlug.run_sign_in(strategy, params, options)

  def tokens_required?(_strategy), do: true
end
