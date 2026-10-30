defmodule Lagrange.ModelAccess.WrapperDrainTest do
  @moduledoc "The launch wrapper forwards a child's last output whatever the monotonic clock reads."
  use ExUnit.Case, async: true

  @harness ~S"""
  #include <time.h>
  static long long fake_us;
  static int fake_clock(clockid_t id, struct timespec *ts)
  {
      (void) id;
      ts->tv_sec = fake_us / 1000000;
      ts->tv_nsec = (fake_us % 1000000) * 1000;
      return 0;
  }
  #define clock_gettime fake_clock
  #define main muontrap_main
  #include "muontrap.c"
  #undef main

  int main(void)
  {
      int out[2];
      fake_us = 2147483647LL - 5000000;
      if (pipe(stdout_pipe) < 0 || pipe(out) < 0 || dup2(out[1], STDOUT_FILENO) < 0)
          return 2;
      if (write(stdout_pipe[1], "tail", 4) != 4)
          return 2;
      capture_output = 1;
      drain_stdio();
      fcntl(out[0], F_SETFL, O_NONBLOCK);
      char buf[8];
      ssize_t got = read(out[0], buf, sizeof(buf));
      fprintf(stderr, "forwarded %zd bytes", got < 0 ? 0 : got);
      return got == 4 ? 0 : 1;
  }
  """

  @tag :tmp_dir
  @tag subject: "Lagrange.ModelAccess.Cli.Launch/wrapper-drains-output-near-clock-wrap"
  test "output left in the pipe at exit is drained five seconds before the clock passes INT_MAX microseconds",
       %{tmp_dir: dir} do
    source = Path.join(dir, "drain.c")
    binary = Path.join(dir, "drain")
    File.write!(source, @harness)
    c_src = Path.join(Mix.Project.deps_paths().muontrap, "c_src")

    assert {_, 0} =
             System.cmd(
               "cc",
               ~w(-O2 -std=c99 -D_GNU_SOURCE -w -I #{c_src} -o #{binary} #{source}),
               stderr_to_stdout: true
             )

    assert System.cmd(binary, [], stderr_to_stdout: true) == {"forwarded 4 bytes", 0}
  end
end
