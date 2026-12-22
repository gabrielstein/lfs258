# Shared by start.sh and destroy.sh. Sourced, not executed.
# shellcheck shell=bash

LAB_DIR="$ROOT/.lab"
SSH_KEY="$LAB_DIR/id_ed25519"
HA_MARKER="$LAB_DIR/ha"

info() { printf '\n==> %s\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }
die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

need() {
  local cmd
  for cmd in "$@"; do
    command -v "$cmd" >/dev/null || die "'$cmd' is not installed. See 'Requirements' in README.md."
  done
}

confirm() {
  local answer
  read -r -p "$1 [y/N] " answer || true
  [[ "$answer" == [yY] || "$answer" == [yY][eE][sS] ]]
}

# shellcheck source=../lab.env
source "$ROOT/lab.env"
export TF_VAR_libvirt_uri TF_VAR_network_name TF_VAR_storage_pool

if command -v terraform >/dev/null; then
  TF_BIN=terraform
elif command -v tofu >/dev/null; then
  TF_BIN=tofu
else
  die "Neither 'terraform' nor 'tofu' is installed. See 'Requirements' in README.md."
fi

tf() { "$TF_BIN" -chdir="$ROOT/terraform" "$@"; }
vsh() { virsh --connect "$TF_VAR_libvirt_uri" "$@"; }

# Values Terraform needs on every run, including destroy.
load_lab_vars() {
  TF_VAR_ssh_public_key=$(cat "$SSH_KEY.pub" 2>/dev/null || echo none)
  TF_VAR_enable_ha=false
  if [[ -e "$HA_MARKER" ]]; then TF_VAR_enable_ha=true; fi
  export TF_VAR_ssh_public_key TF_VAR_enable_ha
}
