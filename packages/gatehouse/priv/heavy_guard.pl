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
#
# The command runs under a seccomp filter that answers kill(-1, SIG) with
# EPERM (testing/FR-1635): no process of the run signals every process of the
# account. Where the filter cannot be installed the command runs without it,
# with one line on stderr saying why.
use strict;
use warnings;
use POSIX ();

my %prctl = (x86_64 => 157, aarch64 => 167);
my %kill_nr = (x86_64 => 62, aarch64 => 129);
my %audit_arch = (x86_64 => 0xC000003E, aarch64 => 0xC00000B7);

# struct sock_filter: u16 code, u8 jt, u8 jf, u32 k.
sub op { pack 'S C C L', @_ }

# 0 arch; 1 other arch: allow; 2 nr; 3 kill: check; 4 x32 kill: check, else
# allow; 5 low word of the pid; 6 -1: refuse; 7 refuse; 8 allow.
sub filter {
  my ($machine) = @_;
  my $nr = $kill_nr{$machine};
  my $x32 = $machine eq 'x86_64' ? $nr | 0x40000000 : $nr;
  return join '',
    op(0x20, 0, 0, 4),
    op(0x15, 0, 6, $audit_arch{$machine}),
    op(0x20, 0, 0, 0),
    op(0x15, 1, 0, $nr),
    op(0x15, 0, 3, $x32),
    op(0x20, 0, 0, 16),
    op(0x15, 0, 1, 0xFFFFFFFF),
    op(0x06, 0, 0, 0x00050000 | POSIX::EPERM()),
    op(0x06, 0, 0, 0x7fff0000);
}

# 1 when installed, else the reason.
sub shield {
  my $machine = (POSIX::uname())[4];
  return "no seccomp filter for $machine" unless $prctl{$machine};
  my $program = filter($machine);
  my $fprog = pack 'S x6 J', length($program) / 8, unpack('J', pack('P', $program));
  syscall($prctl{$machine}, 38, 1, 0, 0, 0) == 0 or return "no_new_privs: $!";
  syscall($prctl{$machine}, 22, 2, $fprog, 0, 0) == 0 or return "seccomp: $!";
  return 1;
}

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
  my $shielded = shield();
  print STDERR "heavy guard: runs unshielded: $shielded\n" unless $shielded eq '1';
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
