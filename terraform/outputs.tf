output "nodes" {
  description = "VM name => IP address."
  value       = { for name, n in local.nodes : name => n.ip }
}

output "vm_user" {
  description = "Login user on the VMs."
  value       = var.vm_user
}

# start.sh writes this to .lab/inventory.yml
output "ansible_inventory" {
  description = "Ansible inventory in YAML."
  value = yamlencode({
    all = {
      vars = {
        ansible_user = var.vm_user
        lab_hosts    = local.all_ips
      }
      children = {
        for group in ["control_plane", "workers", "ha_control_plane", "proxy"] : group => {
          hosts = { for name, n in local.nodes : name => { ansible_host = n.ip } if n.group == group }
        }
      }
    }
  })
}
