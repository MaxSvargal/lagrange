#!/usr/bin/env perl
# The guard of one queued heavy run (testing/FR-1355, design D2 to D4):
#
#   perl heavy_guard.pl RECORD PATH ARGS...
#
# Runs PATH ARGS... in its own process group. Its own command line holds the
# command's words, so a kill by pattern (`pkill -f`) reaches it too. On TERM,
# INT, HUP or QUIT it appends one line to RECORD, tab-separated:
#
#   SIGNAME  SENDER_PID  SENDER_ARGS  SENDER_CWD
#
# (`gone` for what the system no longer shows), passes the signal to the
# command's group, KILLs that group 10 seconds on, and exits with 128 plus the
# first signal's number whatever the command's own status. Without a signal it
# exits with the command's status, 128 plus the signal for a command a signal
# ended.
use strict;
use warnings;
use POSIX ();

my ($record, $path, @args) = @ARGV;
die "usage: heavy_guard.pl RECORD PATH [ARGS...]\n" unless defined $path;

my $grace = 10;
my %number = (
  TERM => POSIX::SIGTERM(),
  INT  => POSIX::SIGINT(),
  HUP  => POSIX::SIGHUP(),
  QUIT => POSIX::SIGQUIT()
);

my $guard = $$;
my $child = 0;
my $first;
my $killed = 0;

sub field {
  my ($text) = @_;
  return 'gone' unless defined $text && length $text;
  $text =~ s/[\t\r\n\0]+/ /g;
  $text =~ s/^\s+|\s+$//g;
  return length $text ? $text : 'gone';
}

# The sender's command line and working directory, read at once: it may exit
# in microseconds, as `pkill` does.
sub sender {
  my ($pid) = @_;
  return ('gone', 'gone') unless $pid && $pid =~ /^\d+$/;

  if (open my $fh, '<', "/proc/$pid/cmdline") {
    local $/;
    my $args = <$fh>;
    close $fh;
    $args =~ s/\0/ /g if defined $args;
    return (field($args), field(readlink "/proc/$pid/cwd"));
  }

  my $args = `ps -ww -o args= -p $pid 2>/dev/null`;
  my $lsof = `lsof -a -p $pid -d cwd -Fn 2>/dev/null`;
  my ($cwd) = defined $lsof ? $lsof =~ /^n(.*)$/m : ();
  return (field($args), field($cwd));
}

sub caught {
  my ($name, $info) = @_;
  # A signal that reached the child before its exec ends it as the default would.
  POSIX::_exit(128 + $number{$name}) if $$ != $guard;

  my $pid = ref $info eq 'HASH' ? $info->{pid} : undef;
  my ($args, $cwd) = sender($pid);

  if (open my $out, '>>', $record) {
    print $out join("\t", "SIG$name", field($pid), $args, $cwd), "\n";
    close $out;
  }

  $first = $number{$name} unless defined $first;
  kill $name, -$child if $child;
  alarm $grace unless $killed;
}

sub kill_group {
  $killed = 1;
  kill 'KILL', -$child if $child;
}

my $blocked = POSIX::SigSet->new(values %number);
my $before = POSIX::SigSet->new;
POSIX::sigprocmask(POSIX::SIG_BLOCK(), $blocked, $before);

# Perl passes the sender only to an immediate handler (`safe(0)`). The guard
# waits in `waitpid` all the time, so a handler runs between system calls,
# never inside an allocation; the handler masks the four signals and ALRM, so
# no handler interrupts another.
my $masked = POSIX::SigSet->new(values %number, POSIX::SIGALRM());

for my $name (keys %number) {
  my $action = POSIX::SigAction->new(\&caught, $masked, POSIX::SA_SIGINFO());
  $action->safe(0);
  POSIX::sigaction($number{$name}, $action) or die "heavy guard: sigaction $name: $!\n";
}

$SIG{ALRM} = \&kill_group;

$child = fork();
die "heavy guard: fork: $!\n" unless defined $child;

if ($child == 0) {
  POSIX::setpgid(0, 0);
  POSIX::sigprocmask(POSIX::SIG_SETMASK(), $before);
  { no warnings 'exec'; exec { $path } $path, @args; }
  print STDERR "heavy guard: cannot run $path: $!\n";
  POSIX::_exit(127);
}

POSIX::setpgid($child, $child);
POSIX::sigprocmask(POSIX::SIG_SETMASK(), $before);

my $status;
while (1) {
  my $reaped = waitpid($child, 0);
  if ($reaped == $child) { $status = $?; last; }
  if ($reaped == -1 && !$!{EINTR}) { $status = 255 << 8; last; }
}

if (defined $first) {
  # The command ended; what it started gets the rest of the grace, then KILL.
  until ($killed || !kill(0, -$child)) { select(undef, undef, undef, 0.1); }
  POSIX::_exit(128 + $first);
}

POSIX::_exit($status & 127 ? 128 + ($status & 127) : $status >> 8);
