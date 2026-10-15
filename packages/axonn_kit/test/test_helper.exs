ExUnit.start()

if System.get_env("AXONN_TEST_PASSES") do
  Code.require_file("../../../ops/lib/test_closure/recorder.ex", __DIR__)
  Ops.TestClosure.Recorder.attach()
end
