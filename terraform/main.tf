locals {
  # Prefix of libvirt domains and volumes; start.sh relies on it. The hostnames
  # inside the VMs have no prefix.
  name_prefix = "lfs258-"

  # Every VM the lab knows. The address is first_host + offset.
  all_nodes = {
    cp       = { offset = 0, group = "control_plane", ha = false, size = var.node_size }
    worker   = { offset = 1, group = "workers", ha = false, size = var.node_size }
    cp2      = { offset = 2, group = "ha_control_plane", ha = true, size = var.ha_node_size }
    cp3      = { offset = 3, group = "ha_control_plane", ha = true, size = var.ha_node_size }
    ha-proxy = { offset = 4, group = "proxy", ha = true, size = var.proxy_size }
  }

  # Addresses of all possible nodes, so /etc/hosts is complete from the start.
  all_ips = { for name, n in local.all_nodes : name => cidrhost(var.lan_cidr, var.first_host + n.offset) }

  nodes = { for name, n in local.all_nodes : name => merge(n, {
    ip  = local.all_ips[name]
    mac = format("52:54:00:25:80:%02x", var.first_host + n.offset)
  }) if var.enable_ha || !n.ha }

  prefix_length = split("/", var.lan_cidr)[1]
}

# --- Disks --------------------------------------------------------------------

# Read-only base image, downloaded once and shared by all VMs.
resource "libvirt_volume" "base" {
  name = "${local.name_prefix}noble-base.qcow2"
  pool = var.storage_pool

  target = {
    format = { type = "qcow2" }
  }

  create = {
    content = { url = var.image_url }
  }

  # Replacing the base image would break the disks built on top of it.
  # To use another image: destroy.sh, then start.sh.
  lifecycle {
    ignore_changes = [create]
  }
}

# Copy-on-write root disk per VM. cloud-init grows the filesystem on first boot.
resource "libvirt_volume" "root" {
  for_each = local.nodes

  name     = "${local.name_prefix}${each.key}.qcow2"
  pool     = var.storage_pool
  capacity = each.value.size.disk_gib * 1024 * 1024 * 1024

  target = {
    format = { type = "qcow2" }
  }

  backing_store = {
    path   = libvirt_volume.base.path
    format = { type = "qcow2" }
  }
}

# --- cloud-init ---------------------------------------------------------------

resource "libvirt_cloudinit_disk" "seed" {
  for_each = local.nodes

  name = "${local.name_prefix}${each.key}-seed"

  meta_data = yamlencode({
    instance-id    = "${local.name_prefix}${each.key}"
    local-hostname = each.key
  })

  user_data = join("\n", ["#cloud-config", yamlencode({
    users = [{
      name                = var.vm_user
      groups              = ["sudo"]
      shell               = "/bin/bash"
      sudo                = "ALL=(ALL) NOPASSWD:ALL"
      lock_passwd         = true
      ssh_authorized_keys = [var.ssh_public_key]
    }]
    ssh_pwauth = false
  })])

  network_config = yamlencode({
    version = 2
    ethernets = {
      lan = {
        match       = { macaddress = each.value.mac }
        dhcp4       = false
        dhcp6       = false
        addresses   = ["${each.value.ip}/${local.prefix_length}"]
        routes      = [{ to = "default", via = var.gateway }]
        nameservers = { addresses = var.dns_servers }
      }
    }
  })
}

resource "libvirt_volume" "seed" {
  for_each = local.nodes

  name = "${local.name_prefix}${each.key}-seed.iso"
  pool = var.storage_pool

  create = {
    content = { url = libvirt_cloudinit_disk.seed[each.key].path }
  }

  # The provider keeps the generated ISO in /tmp. After a reboot of the KVM host
  # it is gone and gets regenerated; without this the volume of a running VM
  # would be replaced as well. cloud-init only reads it on first boot.
  lifecycle {
    ignore_changes = [create]
  }
}

# --- VMs ----------------------------------------------------------------------

resource "libvirt_domain" "node" {
  for_each = local.nodes

  name        = "${local.name_prefix}${each.key}"
  description = "LFS258 lab: ${each.key} (${each.value.ip})"
  type        = "kvm"
  vcpu        = each.value.size.vcpu
  memory      = each.value.size.memory_mib
  memory_unit = "MiB"
  running     = true

  # Current container images are often built for x86-64-v2 or later, which
  # QEMU's default CPU model does not provide.
  cpu = { mode = "host-passthrough" }

  # Needed for a clean "virsh shutdown".
  features = { acpi = true }

  os = {
    type         = "hvm"
    type_arch    = "x86_64"
    type_machine = "q35"
  }

  devices = {
    disks = [
      {
        source = { file = { file = libvirt_volume.root[each.key].path } }
        target = { dev = "vda", bus = "virtio" }
        driver = { name = "qemu", type = "qcow2" }
      },
      {
        device = "cdrom"
        source = { file = { file = libvirt_volume.seed[each.key].path } }
        target = { dev = "sda", bus = "sata" }
        driver = { name = "qemu", type = "raw" }
      },
    ]

    interfaces = [
      {
        model  = { type = "virtio" }
        mac    = { address = each.value.mac }
        source = { network = { network = var.network_name } }
      },
    ]

    # Serial console for "virsh console".
    consoles = [
      { target = { type = "serial", port = 0 } },
    ]
  }
}
