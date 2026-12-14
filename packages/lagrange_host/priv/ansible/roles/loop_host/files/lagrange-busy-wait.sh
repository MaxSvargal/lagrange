# shellcheck shell=sh
# Managed by ops/ansible (role loop_host, deployment/FR-2639): a login shell's VMs run with scheduler busy-wait off,
# and an ERL_AFLAGS that already holds +sbwt stays as it is.
case " ${ERL_AFLAGS:-} " in
  *" +sbwt "*) ;;
  *) ERL_AFLAGS="${ERL_AFLAGS:+$ERL_AFLAGS }+sbwt none +sbwtdcpu none +sbwtdio none"; export ERL_AFLAGS ;;
esac
