#!/usr/bin/env bash
# Delete the LFS258 lab: all VMs, their disks and the generated files in .lab/.
set -euo pipefail

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

yes=false
case "${1:-}" in
  "")        ;;
  --yes)     yes=true ;;
  -h|--help) echo "Usage: ./destroy.sh [--yes]"; exit 0 ;;
  *)         echo "Usage: ./destroy.sh [--yes]" >&2; exit 2 ;;
esac

# shellcheck source=scripts/common.sh
source "$ROOT/scripts/common.sh"
load_lab_vars

if ! $yes; then
  echo "This deletes all LFS258 VMs and everything stored on them:"
  tf state list 2>/dev/null | grep libvirt_domain || echo "  (no VMs in the Terraform state)"
  confirm "Continue?" || die "Cancelled, nothing was deleted."
fi

info "Deleting the VMs"
tf init -input=false >/dev/null
tf destroy -input=false -auto-approve

rm -rf -- "$LAB_DIR"
info "The lab is gone. The libvirt network and storage pool were not touched."
