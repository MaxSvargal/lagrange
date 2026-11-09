Code.require_file("support/tree_fixture.exs", __DIR__)
Gatehouse.Tests.Recorder.attach()
Code.require_file("support/history_fixture.exs", __DIR__)
ExUnit.start()
