# --- KVM host -----------------------------------------------------------------

variable "libvirt_uri" {
  description = "libvirt connection URI of the KVM host. Set in lab.env."
  type        = string
  default     = "qemu:///system"
}

variable "network_name" {
  description = "Existing libvirt network the VMs attach to. Must be bridged to the LAN. Set in lab.env."
  type        = string
  default     = "default"
}

variable "storage_pool" {
  description = "Existing libvirt storage pool for the VM disks. Set in lab.env."
  type        = string
  default     = "default"
}

# --- LAN ----------------------------------------------------------------------

variable "lan_cidr" {
  description = "LAN the VMs are bridged into."
  type        = string
  default     = "192.168.2.0/24"
}

variable "first_host" {
  description = "Host number of the first VM. The lab may use this address and the nine after it."
  type        = number
  default     = 80
}

variable "gateway" {
  description = "Default gateway of the VMs."
  type        = string
  default     = "192.168.2.1"
}

variable "dns_servers" {
  description = "DNS servers of the VMs."
  type        = list(string)
  default     = ["192.168.2.2"]
}

# --- VMs ----------------------------------------------------------------------

variable "image_url" {
  description = "Ubuntu 24.04 LTS cloud image (qcow2, amd64)."
  type        = string
  default     = "https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img"
}

variable "vm_user" {
  description = "Login user created on every VM, with passwordless sudo."
  type        = string
  default     = "student"
}

variable "ssh_public_key" {
  description = "Public key authorised for vm_user. Set by start.sh."
  type        = string
}

variable "enable_ha" {
  description = "Also create cp2, cp3 and ha-proxy for the high availability lab. Set by start.sh --with-ha."
  type        = bool
  default     = false
}

variable "node_size" {
  description = "Size of cp and worker."
  type        = object({ vcpu = number, memory_mib = number, disk_gib = number })
  default     = { vcpu = 2, memory_mib = 8192, disk_gib = 20 }
}

variable "ha_node_size" {
  description = "Size of the extra control plane nodes cp2 and cp3."
  type        = object({ vcpu = number, memory_mib = number, disk_gib = number })
  default     = { vcpu = 2, memory_mib = 4096, disk_gib = 20 }
}

variable "proxy_size" {
  description = "Size of ha-proxy."
  type        = object({ vcpu = number, memory_mib = number, disk_gib = number })
  default     = { vcpu = 1, memory_mib = 2048, disk_gib = 20 }
}
