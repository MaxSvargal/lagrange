Application.put_env(:axonn_payments, :req_options, plug: AxonnPayments.Fake)
ExUnit.start()
