import Config

if config_env() not in [:test, :prod] do
  {loader, _binding} = Code.eval_file(Path.expand("dotenv_load.exs", __DIR__))
  loader.()
end
