packer {
  required_plugins {
    goss = {
      version = ">= 3.2.0"
      source  = "github.com/yaleuniversity/goss"
    }
    qemu = {
      version = ">= 1.1.4"
      source  = "github.com/hashicorp/qemu"
    }
  }
}

variable "ssh_password" {
  type    = string
  default = "packer"
}

variable "image_iso_url_debian13" {
  type    = string
  default = "https://cdimage.debian.org/debian-cd/current/amd64/iso-cd/debian-13.5.0-amd64-netinst.iso"
}

variable "image_iso_checksum_debian13" {
  type    = string
  default = "sha256:95838884f5ea6c82421dfe6baaa5a639dbbe6756c1e380f9fe7a7cb0c1949d2a"
}

variable "image_iso_url_ubuntu24" {
  type    = string
  default = "https://releases.ubuntu.com/noble/ubuntu-24.04.4-live-server-amd64.iso"
}

variable "image_iso_checksum_ubuntu24" {
  type    = string
  default = "sha256:e907d92eeec9df64163a7e454cbc8d7755e8ddc7ed42f99dbc80c40f1a138433"
}

source "qemu" "debian13" {
  iso_url          = var.image_iso_url_debian13
  iso_checksum     = var.image_iso_checksum_debian13
  vm_name          = "debian13-upstream.qcow2"
  output_directory = "output/debian13-upstream"
  disk_compression = true
  skip_compaction  = false
  shutdown_command = "echo '${var.ssh_password}' | sudo -S shutdown -P now"
  disk_size        = "20G"
  format           = "qcow2"
  memory           = 2048
  cpus             = 2
  accelerator      = "kvm"
  headless         = true
  http_directory   = "packer/http/debian13"
  boot_wait        = "5s"
  boot_command = [
    "<esc><wait>",
    "install <wait>",
    "auto=true <wait>",
    "priority=critical <wait>",
    "debconf/frontend=noninteractive <wait>",
    "preseed/url=http://{{ .HTTPIP }}:{{ .HTTPPort }}/preseed.cfg <wait>",
    "<enter><wait>"
  ]
  ssh_username  = "packer"
  ssh_password  = var.ssh_password
  ssh_host      = "127.0.0.1"
  ssh_port      = 22
  ssh_timeout   = "30m"
  host_port_min = 4224
  host_port_max = 4230
}

source "qemu" "ubuntu24" {
  iso_url          = var.image_iso_url_ubuntu24
  iso_checksum     = var.image_iso_checksum_ubuntu24
  vm_name          = "ubuntu24-upstream.qcow2"
  output_directory = "output/ubuntu24-upstream"
  disk_compression = true
  skip_compaction  = false
  shutdown_command = "echo '${var.ssh_password}' | sudo -S shutdown -P now"
  disk_size        = "20G"
  format           = "qcow2"
  memory           = 2048
  cpus             = 2
  accelerator      = "kvm"
  headless         = true
  http_directory   = "packer/http/ubuntu24"
  boot_wait        = "5s"
  boot_command = [
    "<wait5s>",
    "e<wait>",
    "<down><down><down><end>",
    " autoinstall quiet ds=\"nocloud-net;s=http://{{.HTTPIP}}:{{.HTTPPort}}/\" ",
    "<f10>"
  ]
  ssh_username  = "packer"
  ssh_password  = var.ssh_password
  ssh_host      = "127.0.0.1"
  ssh_port      = 22
  ssh_timeout   = "30m"
  host_port_min = 4224
  host_port_max = 4230
}

build {
  name = "upstream"
  sources = [
    "source.qemu.debian13",
    "source.qemu.ubuntu24"
  ]

  provisioner "shell" {
    environment_vars = [
      "DEBIAN_FRONTEND=noninteractive",
      "UCF_FORCE_CONFFOLD=1",
      "PACKER_SOURCE_NAME=${source.name}"
    ]
    inline = [
      "sudo apt-get update",
      "sudo apt-get install -y --no-install-recommends python3-minimal",
      "sudo apt-get dist-upgrade -y -o Dpkg::Options::=\"--force-confdef\" -o Dpkg::Options::=\"--force-confnew\"",
      "sudo apt-get autoremove -y --purge",
      "sudo apt-get clean",
      "sudo rm -rf /var/lib/apt/lists/*",
      "sudo rm -rf /usr/share/doc/* /usr/share/man/* /usr/share/info/* /usr/share/locale/*",
      "sudo find /var/log -type f -exec truncate --size=0 {} +",
      "sudo rm -f /etc/cloud/cloud-init.disabled",
      "[ \"$PACKER_SOURCE_NAME\" = \"ubuntu24\" ] && sudo cloud-init clean --logs --seed || sudo cloud-init clean --logs"
    ]
  }

  provisioner "file" {
    source      = "tests"
    destination = "/tmp/tests"
  }

  provisioner "goss" {
    tests        = ["tests/${source.name}/goss.yaml"]
    goss_file    = "/tmp/tests/${source.name}/goss.yaml"
    vars_file    = "tests/shared_vars.yaml"
    skip_install = false
  }

  provisioner "shell" {
    inline = [
      "sudo dd if=/dev/zero of=/zerofile bs=1M || true",
      "sudo sync",
      "sudo rm -f /zerofile"
    ]
  }
}
