# -*- mode: ruby -*-
# Proyecto RAÍZ · Vagrantfile único para las 3 PCs.
#
# Cada PC crea SOLO las VM cuyo campo "pc" coincide con su identidad:
#   - variable de entorno RAIZ_PC (pc1 | pc2 | pc3), o
#   - archivo .raiz-pc en la raíz del repo (lo escribe scripts/remoto.ps1 o bootstrap-pc1.sh).
# La fuente de verdad es inventario/hosts.yml.

require "yaml"

RAIZ_DIR = File.dirname(__FILE__)
PC = (ENV["RAIZ_PC"] || (File.read(File.join(RAIZ_DIR, ".raiz-pc")).strip rescue "")).downcase
abort("Define RAIZ_PC (pc1|pc2|pc3) o crea el archivo .raiz-pc") unless %w[pc1 pc2 pc3].include?(PC)

BOX_DEBIAN  = ENV["RAIZ_BOX_DEBIAN"]  || "bento/debian-13"
BOX_WINDOWS = ENV["RAIZ_BOX_WINDOWS"] || "gusztavvargadr/windows-server-2025-standard"
SATA        = ENV["RAIZ_SATA"]        || "SATA Controller"
# Cómo se unen las sedes: "tailscale" (por defecto) o "lan" (WireGuard directo por el switch).
# Variable RAIZ_RED o archivo .raiz-red en la raíz del repo (lo escribe make RED=...).
RED = (ENV["RAIZ_RED"] || (File.read(File.join(RAIZ_DIR, ".raiz-red")).strip rescue "") || "").downcase
RED_MODO = RED.empty? ? "tailscale" : RED
abort("RAIZ_RED debe ser tailscale o lan") unless %w[tailscale lan].include?(RED_MODO)
WG_PUERTO = 51820
SSH_LAN_PUERTO = 2522   # fuera del rango 2200-2250 que Vagrant usa para su SSH interno

# Recorre el inventario y junta todos los hosts con sus variables.
def recolectar(nodo, acc)
  return acc unless nodo.is_a?(Hash)
  (nodo["hosts"] || {}).each do |nombre, vars|
    acc[nombre] = (acc[nombre] || {}).merge(vars || {})
  end
  (nodo["children"] || {}).each_value { |hijo| recolectar(hijo, acc) }
  acc
end

inventario = YAML.load_file(File.join(RAIZ_DIR, "inventario", "hosts.yml"))
hosts = recolectar(inventario["all"], {}).select { |_, v| v["pc"] == PC && v["ip"] }

LLAVE_PUB = File.join(RAIZ_DIR, "inventario", "llave_ansible.pub")
abort("Falta inventario/llave_ansible.pub (la genera la Persona 1 con 'make secretos')") unless File.exist?(LLAVE_PUB)

Vagrant.configure("2") do |config|
  config.vm.box_check_update = false
  config.vm.synced_folder ".", "/vagrant", disabled: true

  hosts.each do |nombre, h|
    config.vm.define nombre do |m|
      windows = h["so"] == "windows"
      m.vm.box = windows ? BOX_WINDOWS : BOX_DEBIAN
      m.vm.hostname = nombre

      m.vm.network "private_network", ip: h["ip"], netmask: "255.255.255.0",
                   virtualbox__intnet: h["red"]
      # Modo lan: la PC reenvía el UDP de WireGuard de su IP del switch al gateway.
      if RED_MODO == "lan" && nombre.include?("-gw")
        m.vm.network "forwarded_port", id: "wireguard", guest: WG_PUERTO, host: WG_PUERTO,
                     protocol: "udp", host_ip: "0.0.0.0"
        # SSH del gateway accesible desde el switch: Ansible lo configura sin depender del túnel.
        m.vm.network "forwarded_port", id: "ssh-lan", guest: 22, host: SSH_LAN_PUERTO, host_ip: "0.0.0.0"
      end
      (h["extra_redes"] || []).each do |r|
        m.vm.network "private_network", ip: r["ip"], netmask: "255.255.255.0",
                     virtualbox__intnet: r["red"]
      end

      m.vm.provider "virtualbox" do |vb|
        vb.name = "raiz-#{nombre}"
        vb.memory = h["ram_mb"] || 1024
        vb.cpus = h["cpus"] || 1
        vb.linked_clone = true
        vb.customize ["modifyvm", :id, "--audio-driver", "none"]

        # Discos extra (RAID del NAS). Se crean solo la primera vez.
        if (d = h["discos"])
          (1..d["cantidad"]).each do |n|
            ruta = File.join(RAIZ_DIR, ".vagrant", "discos", "#{nombre}-d#{n}.vdi")
            next if File.exist?(ruta)
            vb.customize ["createmedium", "disk", "--filename", ruta, "--size", d["tam_mb"], "--format", "VDI"]
            vb.customize ["storageattach", :id, "--storagectl", SATA, "--port", n, "--device", 0,
                          "--type", "hdd", "--medium", ruta]
          end
        end
      end

      if windows
        m.vm.communicator = "winrm"
        m.vm.guest = :windows
        m.vm.boot_timeout = 900
        m.vm.provision "shell", name: "raiz-bootstrap",
                       path: "aprovisionamiento/vagrant/bootstrap-windows.ps1",
                       args: ["-Gateway", h["gw"]]
      else
        # Los gateways y el nodo de control montan el repo en /raiz (para correr Ansible).
        if nombre.include?("-gw") || nombre.include?("-ctl")
          m.vm.synced_folder ".", "/raiz", mount_options: ["dmode=775", "fmode=664"]
        end
        if nombre.include?("-ctl")
          secretos = File.join(Dir.home, ".raiz")
          m.vm.synced_folder secretos, "/secretos", mount_options: ["dmode=700", "fmode=600"] if File.directory?(secretos)
        end
        m.vm.provision "shell", name: "raiz-bootstrap",
                       path: "aprovisionamiento/vagrant/bootstrap-linux.sh",
                       args: [h["gw"].to_s, File.read(LLAVE_PUB).strip]
      end
    end
  end
end
