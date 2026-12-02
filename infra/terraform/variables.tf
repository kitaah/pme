variable "vm_name" {
  type    = string
  default = "pme-vm"
}

variable "vcpus" {
  type    = number
  default = 4
}

variable "memory_mb" {
  type    = number
  default = 8192
}

variable "disk_gb" {
  type    = number
  default = 40
}

variable "base_image_path" {
  description = "Image Ubuntu 24.04 cloud deja telechargee"
  type        = string
  default     = "/var/lib/libvirt/images/noble-server-cloudimg-amd64.img"
}
