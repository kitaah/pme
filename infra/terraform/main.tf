terraform {
  required_version = ">= 1.6"
  required_providers {
    libvirt = {
      source  = "dmacvicar/libvirt"
      version = "~> 0.8.3" # serie 0.8 : syntaxe ci-dessous. La 0.9 a un schema different.
    }
  }
}

provider "libvirt" {
  uri = "qemu:///system"
}

# Disque de la VM : 40 Go maximum, base sur l'image Ubuntu 24.04 cloud deja presente dans le pool libvirt "images"
# (celle que libvirt utilisait deja pour l'ancienne VM : pas de copie).
resource "libvirt_volume" "disk" {
  name             = "${var.vm_name}.qcow2"
  pool             = "images"
  base_volume_name = "noble-server-cloudimg-amd64.img"
  base_volume_pool = "images"
  format           = "qcow2"
  size             = var.disk_gb * 1024 * 1024 * 1024
}

# cloud-init : le fichier existant du depot, inchange
resource "libvirt_cloudinit_disk" "init" {
  name      = "${var.vm_name}-init.iso"
  pool      = "images"
  user_data = file("${path.module}/../../ansible/vm/user-data.yaml")
}

resource "libvirt_domain" "vm" {
  name       = var.vm_name
  memory     = var.memory_mb
  vcpu       = var.vcpus
  autostart  = false
  qemu_agent = false # meme canal que --channel ... org.qemu.guest_agent.0

  cloudinit = libvirt_cloudinit_disk.init.id

  cpu {
    mode = "host-model" # processeur proche de celui de l'ordinateur (le modele par defaut est tres limite)
  }

  network_interface {
    network_name   = "default" # reseau NAT 192.168.122.0/24
    wait_for_lease = true
  }

  disk {
    volume_id = libvirt_volume.disk.id
  }

  console {
    type        = "pty"
    target_port = "0"
    target_type = "serial"
  }
}