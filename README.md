# Packer Debian QEMU Images

[![Lint](https://github.com/gibbs/packer-debian-qemu/actions/workflows/lint.yml/badge.svg)](https://github.com/gibbs/packer-debian-qemu/actions/workflows/lint.yml)

Packer configurations for creating clean, unoptimised, upstream-based Debian
and Ubuntu QEMU images designed for further extension.

## Build

To initialise and build the images, run the following commands:

```bash
packer init packer/upstream.pkr.hcl

# Debian
packer build --force -only="upstream.qemu.debian13" packer/upstream.pkr.hcl

# Ubuntu
packer build --force -var-file="packer/secrets.pkrvars.hcl" -only="upstream.qemu.ubuntu24" packer/upstream.pkr.hcl
```

## Security Considerations

For convenience during development, the generated images include the following
configurations. These should be removed from any final production builds:

- A `packer` provisioning user with the weak password `packer`.
- `sudo` installed on the system.
- Passwordless sudo privileges configured for the `packer` user.
- The packer user assigned to both the `sudo` and `adm` groups (on Ubuntu).
- An OpenSSH server installed with insecure defaults to facilitate future
provisioning.

## Extension Example

The base (upstream) QEMU image can be extended by using it as a source:

```terraform
source "qemu" "debian13" {
  iso_url      = "../packer-debian-qemu/output/debian13-upstream/debian13-upstream.qcow2"
  iso_checksum = "none"
  disk_image   = true

  # ...
}
```

### Full Example

Below is a complete example of how to extend the base image using Ansible and
Goss:

```terraform
packer {
  required_plugins {
    ansible = {
      version = ">= 1.1.0"
      source  = "[github.com/hashicorp/ansible](https://github.com/hashicorp/ansible)"
    }
    goss = {
      version = ">= 3.2.0"
      source  = "[github.com/yaleuniversity/goss](https://github.com/yaleuniversity/goss)"
    }
    qemu = {
      version = ">= 1.1.4"
      source  = "[github.com/hashicorp/qemu](https://github.com/hashicorp/qemu)"
    }
  }
}

variable "pre_provision_breakpoint" {
  type    = bool
  default = false
}

variable "post_provision_breakpoint" {
  type    = bool
  default = false
}

variable "root_password" {
  type      = string
  sensitive = true
}

variable "ssh_password" {
  type    = string
  default = "packer"
}

source "qemu" "debian13" {
  vm_name          = "debian13-minimal.qcow2"
  iso_url          = "../packer-debian-qemu/output/debian13-upstream/debian13-upstream.qcow2"
  iso_checksum     = "none"
  disk_image       = true
  output_directory = "output/debian13-minimal"
  shutdown_command = "echo '${var.ssh_password}' | sudo -S shutdown -P now"
  format           = "qcow2"
  memory           = 2048
  cpus             = 2
  accelerator      = "kvm"
  headless         = true
  ssh_username     = "packer"
  ssh_password     = "packer"
  ssh_host         = "127.0.0.1"
  ssh_port         = 22
  ssh_timeout      = "30m"
  host_port_min    = 4224
  host_port_max    = 4224
}

build {
  name    = "minimal"
  sources = ["source.qemu.debian13"]

  dynamic "provisioner" {
    for_each = var.pre_provision_breakpoint ? ["breakpoint"] : []
    labels   = ["breakpoint"]

    content {
      note = "Waiting for inspection as pre_provision_breakpoint is set..."
    }
  }

  provisioner "ansible" {
    playbook_file = "ansible/playbook.yml"
    user          = "packer"
    use_proxy     = true
    extra_arguments = [
      "--extra-vars", "ansible_sudo_pass=${var.ssh_password} root_password=${var.root_password}",
    ]
  }

  dynamic "provisioner" {
    for_each = var.post_provision_breakpoint ? ["breakpoint"] : []
    labels   = ["breakpoint"]

    content {
      note = "Waiting for inspection as post_provision_breakpoint is set..."
    }
  }

  provisioner "file" {
    source      = "tests"
    destination = "/tmp/tests"
  }

  provisioner "goss" {
    tests        = ["tests/debian13/goss.yaml"]
    goss_file    = "/tmp/tests/debian13/goss.yaml"
    vars_file    = "tests/shared_vars.yaml"
    skip_install = false
  }

  provisioner "shell" {
    inline = [
      "sudo rm -f /etc/cloud/cloud-init.disabled",
      "sudo cloud-init clean --logs --seed",
    ]
  }
}
```
