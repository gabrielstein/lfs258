#!/usr/bin/env bash
# Build the LFS258 lab: VMs with Terraform, Kubernetes with Ansible.
set -euo pipefail

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

usage() {
  cat <<'EOF'
Usage: ./start.sh [options]

  --with-ha    also create cp2, cp3 and ha-proxy for the high availability lab
  --vms-only   create the VMs only; install Kubernetes yourself
  --yes        do not ask before changing an existing lab
  -h, --help   show this help

Safe to run again: it starts stopped VMs and finishes an interrupted build.
EOF
}

with_ha=false vms_only=false yes=false
while (($#)); do
  case "$1" in
    --with-ha)  with_ha=true ;;
    --vms-only) vms_only=true ;;
    --yes)      yes=true ;;
    -h|--help)  usage; exit 0 ;;
    *)          usage >&2; exit 2 ;;
  esac
  shift
done

# shellcheck source=scripts/common.sh
source "$ROOT/scripts/common.sh"

check_network() {
  local xml bridge bridged="<forward[^>]*mode=['\"]bridge['\"]"
  xml=$(vsh net-dumpxml "$TF_VAR_network_name" 2>/dev/null) ||
    die "libvirt network '$TF_VAR_network_name' does not exist. See 'Network' in README.md."
  [[ $(LC_ALL=C vsh net-info "$TF_VAR_network_name") =~ Active:[[:space:]]+yes ]] ||
    die "libvirt network '$TF_VAR_network_name' is not active. Run: virsh net-start $TF_VAR_network_name"

  if [[ ! "$xml" =~ $bridged ]]; then
    die "libvirt network '$TF_VAR_network_name' is not bridged to your LAN, so the VMs
would not be reachable on their addresses. See 'Network' in README.md."
  fi
  bridge=$(sed -n "s/.*<bridge name=[\"']\([^\"']*\)[\"'].*/\1/p" <<<"$xml" | head -n1)
  [[ -n "$bridge" ]] ||
    warn "The network has no host bridge (macvtap?). The KVM host itself may be unable to reach the VMs."
}

check_free_addresses() {
  local name ip
  while IFS='=' read -r name ip; do
    [[ -n "$ip" ]] || continue
    if vsh dominfo "lfs258-$name" >/dev/null 2>&1; then continue; fi
    if ping -c1 -W1 "$ip" >/dev/null 2>&1; then
      die "$ip (planned for $name) already answers on your network. Free it first."
    fi
  done < <(echo 'join(",", [for name, n in local.nodes : "${name}=${n.ip}"])' |
    tf console 2>/dev/null | tr -d '"' | tr ',' '\n')
}

info "Checking the KVM host"
need virsh ssh ssh-keygen ping
$vms_only || need ansible-playbook
vsh version >/dev/null ||
  die "Cannot connect to $TF_VAR_libvirt_uri. Is libvirtd running, and are you in the 'libvirt' group?"
check_network
vsh pool-info "$TF_VAR_storage_pool" >/dev/null 2>&1 ||
  die "libvirt storage pool '$TF_VAR_storage_pool' does not exist. See 'Troubleshooting' in README.md."

mkdir -p "$LAB_DIR"
chmod 700 "$LAB_DIR"
[[ -f "$SSH_KEY" ]] || ssh-keygen -q -t ed25519 -N '' -C lfs258-lab -f "$SSH_KEY"
# Remembered until destroy.sh, so a later plain ./start.sh keeps the HA nodes.
if $with_ha; then touch "$HA_MARKER"; fi
load_lab_vars

info "Creating the VMs"
tf init -input=false
check_free_addresses
if $yes || [[ -z $(tf state list 2>/dev/null) ]]; then
  tf apply -input=false -auto-approve
else
  # An existing lab: show the plan and ask, in case it would replace a VM.
  tf apply
fi

tf output -raw ansible_inventory >"$LAB_DIR/inventory.yml"
nodes=$(tf output -json nodes | tr -d '{}" \n' | tr ',' '\n')

{
  while IFS=':' read -r name ip; do
    printf 'Host %s\n  HostName %s\n' "$name" "$ip"
  done <<<"$nodes"
  cat <<EOF
Host *
  User $(tf output -raw vm_user)
  IdentityFile "$SSH_KEY"
  IdentitiesOnly yes
  UserKnownHostsFile "$LAB_DIR/known_hosts"
  StrictHostKeyChecking accept-new
EOF
} >"$LAB_DIR/ssh_config"

if $vms_only; then
  info "The VMs are created. They need about a minute to boot."
else
  info "Installing Kubernetes (this takes several minutes)"
  ANSIBLE_CONFIG="$ROOT/ansible/ansible.cfg" ansible-playbook \
    -i "$LAB_DIR/inventory.yml" \
    --ssh-common-args="-F '$LAB_DIR/ssh_config'" \
    -e "{\"lab_dir\": \"$LAB_DIR\"}" \
    "$ROOT/ansible/site.yml"
  info "The lab is ready"
fi

printf '%s\n' "$nodes" | tr ':' '\t'
printf '\nLog in:    ssh -F .lab/ssh_config cp\n'
$vms_only || printf 'From here: kubectl --kubeconfig .lab/kubeconfig get nodes\n'
