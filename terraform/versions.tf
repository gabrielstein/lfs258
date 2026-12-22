terraform {
  required_version = ">= 1.5.0"

  required_providers {
    # 0.9.x has a different schema from 0.8.x, and it is still changing
    # between releases, so the exact version is pinned.
    libvirt = {
      source  = "dmacvicar/libvirt"
      version = "0.9.9"
    }
  }
}

provider "libvirt" {
  uri = var.libvirt_uri
}
