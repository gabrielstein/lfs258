# lfs258

Deployment from LFS258 Lab

A Kubernetes lab on KVM for the Linux Foundation course
**LFS258 – Kubernetes Fundamentals**. Terraform creates the VMs, Ansible installs
Kubernetes, and two scripts wrap everything:

```bash
./start.sh      # build the lab
./destroy.sh    # delete it again
```

This is not an official Linux Foundation project and contains no course material.

## What you get

| VM | IP | vCPU | RAM | Disk | Created | Role |
| --- | --- | --- | --- | --- | --- | --- |
| `cp` | 192.168.2.80 | 2 | 8 GiB | 20 GiB | always | control plane, alias `k8scp` |
| `worker` | 192.168.2.81 | 2 | 8 GiB | 20 GiB | always | worker |
| `cp2` | 192.168.2.82 | 2 | 4 GiB | 20 GiB | `--with-ha` | for the high availability lab |
| `cp3` | 192.168.2.83 | 2 | 4 GiB | 20 GiB | `--with-ha` | for the high availability lab |
| `ha-proxy` | 192.168.2.84 | 1 | 2 GiB | 20 GiB | `--with-ha` | plain Ubuntu, for HAProxy |

192.168.2.85 to 192.168.2.89 stay free. Router: 192.168.2.1. DNS: 192.168.2.2.
In libvirt the VMs are called `lfs258-cp`, `lfs258-worker` and so on.

| Component | Version |
| --- | --- |
| OS | Ubuntu 24.04 LTS cloud image, amd64 |
| Kubernetes (kubeadm, kubelet, kubectl) | 1.35.2, packages on hold |
| Container runtime | containerd, from the Docker repository, systemd cgroups |
| Pod network | Cilium 1.19.12, pod subnet 10.200.0.0/16 |

### How it relates to the course

- The course was [updated to Kubernetes 1.35.2](https://forum.linuxfoundation.org/discussion/871384/lfs258-updated-to-kubernetes-1-35-2-6-3-2026)
  in June 2026. That is the newest course update found in December 2026. If your lab
  guide names another version, change it in `ansible/group_vars/all.yml` before
  the first start.
- Two VMs named `cp` and `worker` with 2 CPUs, 8 GB RAM, 20 GB disk, one bridged
  interface and Ubuntu 24.04 are what the instructors
  [recommend for local VMs](https://forum.linuxfoundation.org/discussion/868839/how-to-prepare-mac-book-pro-for-kubernetes-labs-vmware).
- `k8scp` is only an alias in `/etc/hosts`, never a hostname.
- **One deliberate difference: the pod subnet.** The commonly used 192.168.0.0/16
  contains your LAN 192.168.2.0/24, so pods would collide with the nodes, the
  router and the DNS server. This lab uses 10.200.0.0/16. Whenever a lab step
  mentions 192.168.0.0/16 for pods, use 10.200.0.0/16.
- `start.sh` ends with a finished two-node cluster, and `cp` also accepts normal
  pods. To do the installation chapter by hand, use `./start.sh --vms-only`.

## Requirements

On the KVM host:

- an x86_64 Linux machine with KVM, and about 16 GiB of free RAM (26 GiB with `--with-ha`)
- wired LAN with a Linux bridge (see [Network](#network))
- libvirt with an active storage pool called `default`
- `virsh`, `ping`, `ssh`, and `ssh-keygen`
- [Terraform](https://developer.hashicorp.com/terraform/install) 1.5 or later, or OpenTofu
- Ansible (ansible-core 2.15 or later)
- internet access, for the host and for the VMs

On Debian or Ubuntu, everything except Terraform:

```bash
sudo apt install qemu-kvm libvirt-daemon-system libvirt-clients iputils-ping openssh-client ansible
sudo usermod -aG libvirt "$USER"    # then log out and in again
```

## Network

The VMs attach to the libvirt network `default` and use fixed addresses from your
LAN. That only works if `default` is a **bridged** network. A fresh libvirt
installation creates `default` as a NAT network (192.168.122.0/24) instead.
Check yours:

```bash
virsh -c qemu:///system net-dumpxml default
```

If you see `<forward mode='bridge'/>` and a `<bridge name='...'/>`, there is
nothing to do. `start.sh` checks this too and stops if it is wrong. It never
changes the network itself.

### If `default` is still a NAT network

> Redefining `default` disconnects every other VM that uses it, and creating a
> bridge interrupts the network of the host. Do this at the console, not over SSH.

1. The host needs a bridge that contains its LAN interface. `ip -br link show type bridge`
   lists existing ones; `virbr0` is the NAT bridge and does not count. Example
   for netplan, with `enp3s0` as the LAN interface:

   ```yaml
   network:
     version: 2
     ethernets:
       enp3s0:
         dhcp4: false
     bridges:
       br0:
         interfaces: [enp3s0]
         dhcp4: true
   ```

   Test it with `sudo netplan try`, which rolls back unless you confirm.

2. Put the bridge name into `examples/default-bridge-network.xml`, then:

   ```bash
   virsh -c qemu:///system net-dumpxml default > default-backup.xml
   virsh -c qemu:///system net-destroy default
   virsh -c qemu:///system net-undefine default
   virsh -c qemu:///system net-define examples/default-bridge-network.xml
   virsh -c qemu:///system net-start default
   virsh -c qemu:///system net-autostart default
   ```

Exclude 192.168.2.80 to 192.168.2.89 from the DHCP range of your router. A Wi-Fi
interface normally cannot be bridged.

## Build the lab

```bash
git clone https://github.com/gabrielstein/lfs258.git
cd lfs258
./start.sh
```

| Option | Effect |
| --- | --- |
| `--with-ha` | also creates `cp2`, `cp3` and `ha-proxy`; works on an existing lab too |
| `--vms-only` | creates the VMs but installs nothing on them |
| `--yes` | does not ask before changing an existing lab |

`start.sh` does the following:

1. Checks the tools, the libvirt network, the storage pool, and that the
   addresses are free.
2. Creates an SSH key only for this lab.
3. Runs Terraform: Ubuntu image, disks, cloud-init and VMs.
4. Runs Ansible: prepares the VMs, runs `kubeadm init`, installs Cilium, joins
   the worker, and waits until both nodes are Ready.

Log in and look around:

```bash
ssh -F .lab/ssh_config cp
kubectl get nodes -o wide
kubectl get pods -A
```

The user is `student`, with passwordless sudo and SSH key login only. With
`kubectl` on the KVM host you can also use:

```bash
kubectl --kubeconfig .lab/kubeconfig get nodes
```

`.lab/` holds the private SSH key and the cluster admin credentials. It is in
`.gitignore`; do not share it.

### Running `start.sh` again

This is safe. It starts VMs that are stopped, for example after a reboot of the
host, and finishes an interrupted build. If something would change on an existing
lab, Terraform shows the plan and asks first: answer `no` if it wants to destroy
or replace a VM you still need. VMs that are already prepared are not configured
again, so your upgrades and changes from the labs stay.

### High availability lab

```bash
./start.sh --with-ha
```

`cp2` and `cp3` get containerd and the Kubernetes packages but are not joined, and
HAProxy is not installed, because those steps are the exercise. All five names are
already in `/etc/hosts` on every VM. If you have upgraded the cluster in an
earlier lab, upgrade the packages on `cp2` and `cp3` to the same version before
joining them.

## Delete the lab

```bash
./destroy.sh          # asks first
./destroy.sh --yes    # does not ask
```

This deletes the VMs, their disks, the Ubuntu image and `.lab/`. There is no undo.
The libvirt network and storage pool stay as they are.

To pause instead of deleting:

```bash
for vm in lfs258-worker lfs258-cp; do virsh -c qemu:///system shutdown "$vm"; done
./start.sh            # continue later
```

## Settings

| What | Where |
| --- | --- |
| libvirt URI, network and pool names | `lab.env` |
| Kubernetes and Cilium versions, pod subnet | `ansible/group_vars/all.yml` |
| Addresses, VM sizes, image | defaults in `terraform/variables.tf`; override them in `terraform/terraform.tfvars` |

Example `terraform/terraform.tfvars` for a host with less memory:

```hcl
node_size = { vcpu = 2, memory_mib = 4096, disk_gib = 20 }
```

Change settings before the first start, or run `destroy.sh` first.

## Files

```text
start.sh, destroy.sh       build and delete the lab
lab.env                    libvirt settings for both scripts
scripts/common.sh          code shared by both scripts
examples/                  bridged definition of the "default" network
terraform/                 image, disks, cloud-init and VMs
ansible/site.yml           playbook
ansible/roles/common       /etc/hosts
ansible/roles/node         kernel settings, containerd, kubeadm, kubelet, kubectl
ansible/roles/control_plane  kubeadm init, kubeconfig, Cilium
ansible/roles/worker       kubeadm join
.lab/                      generated: SSH key, inventory, kubeconfig (not in Git)
```

## Troubleshooting

**`storage pool 'default' does not exist`**

```bash
virsh -c qemu:///system pool-define-as default dir --target /var/lib/libvirt/images
virsh -c qemu:///system pool-start default
virsh -c qemu:///system pool-autostart default
```

**Ansible hangs at "Wait for SSH".** The VM is not reachable. Watch it boot with
`virsh -c qemu:///system console lfs258-cp` (leave with `Ctrl+]`). Then check that
the bridge contains the LAN interface: `bridge link`.

**The VMs reach each other but not the router, and Docker runs on the host.** Docker
sets the forward policy to DROP, which can also block bridged traffic:

```bash
sudo iptables -I DOCKER-USER -i br0 -o br0 -j ACCEPT
```

**`Permission denied` on a `.qcow2` file when a VM starts.** AppArmor or SELinux is
blocking QEMU. Make sure the pool uses the default path `/var/lib/libvirt/images`,
and look at `sudo dmesg | grep -i denied`.

**The Kubernetes installation stopped halfway.** Fix the reported problem and run
`./start.sh` again. If that does not help, start over with `./destroy.sh`.

## Test status

Checked: shell syntax, YAML syntax, rendering of the kubeadm configuration and
`/etc/hosts` templates, and the flow of `start.sh` and `destroy.sh` with
stand-ins for `terraform`, `virsh` and `ansible-playbook`. The Terraform
attributes were compared with the documentation of provider version 0.9.9.

Not done yet: a run on a real KVM host, `terraform validate`, and
`ansible-playbook --syntax-check`.
