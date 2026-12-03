#!/usr/bin/env bash
# Keep the local Supabase stack off the LAN / tailnet (backend/README.md "Ports").
#
# The Supabase CLI publishes Kong (54321, well-known demo service_role key) and Postgres (54322, postgres/postgres)
# on 0.0.0.0 and [::], and config.jsonc has no bind-address option. Docker's DNAT bypasses UFW on this box, so the
# only effective filter is the DOCKER-USER chain (same idea as homelab-control's IP binding). This script adds
# DROP rules for any NON-loopback source whose ORIGINAL destination port was 54321-54322 (conntrack), for IPv4 and,
# if Docker manages ip6tables, IPv6. Loopback use on the NUC (`supabase`, psql, curl 127.0.0.1) keeps working;
# so does container-to-container traffic (it never targets the published ports).
#
# Host firewall change = OWNER decision (root). Not persistent across reboots / Docker restarts by design.
#   sudo backend/scripts/lan-guard.sh --apply     add the rules (idempotent)
#   sudo backend/scripts/lan-guard.sh --remove    delete them
#   sudo backend/scripts/lan-guard.sh --status    show them
# Optional: UNGOON_ALLOW_SRC=100.65.104.41 (e.g. the Mac's Tailscale IP) is allowed before the drop.
set -euo pipefail
PORTS="54321:54322"
TAG="ungoon-supabase-lan-guard"
allow="${UNGOON_ALLOW_SRC:-}"

rules() { # $1 = iptables binary, $2 = loopback cidr
  local bin="$1" lo="$2"
  [ -n "$allow" ] && [ "$bin" = iptables ] && echo "-p tcp -s $allow -m conntrack --ctorigdstport $PORTS --ctdir ORIGINAL -m comment --comment $TAG -j RETURN"
  echo "-p tcp ! -s $lo -m conntrack --ctorigdstport $PORTS --ctdir ORIGINAL -m comment --comment $TAG -j DROP"
}

each() { # $1 = -C/-I/-D
  local op="$1" bin lo r
  for pair in "iptables 127.0.0.0/8" "ip6tables ::1/128"; do
    read -r bin lo <<<"$pair"
    command -v "$bin" >/dev/null || continue
    "$bin" -n -L DOCKER-USER >/dev/null 2>&1 || { echo "$bin: no DOCKER-USER chain, skipped"; continue; }
    # reverse order for -I so the RETURN ends up above the DROP
    mapfile -t rs < <(rules "$bin" "$lo")
    if [ "$op" = -I ]; then for ((i=${#rs[@]}-1; i>=0; i--)); do
        # shellcheck disable=SC2086
        "$bin" -C DOCKER-USER ${rs[$i]} 2>/dev/null || "$bin" -I DOCKER-USER 1 ${rs[$i]}; done
    else for r in "${rs[@]}"; do
        # shellcheck disable=SC2086
        while "$bin" -C DOCKER-USER $r 2>/dev/null; do "$bin" -D DOCKER-USER $r; done; done
    fi
  done
}

case "${1:---status}" in
  --apply) each -I; echo "lan-guard: applied" ;;
  --remove) each -D; echo "lan-guard: removed" ;;
  --status)
    for bin in iptables ip6tables; do
      command -v "$bin" >/dev/null && { "$bin" -S DOCKER-USER 2>/dev/null | grep -- "$TAG" || echo "$bin: no lan-guard rules"; }
    done ;;
  *) echo "usage: $0 --apply|--remove|--status" >&2; exit 2 ;;
esac
