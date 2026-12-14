Vagrant.configure("2") do |config|
    config.vm.box = "bento/debian-13"
    nodes = [
        { name: "master1", ip: "172.16.119.10", ssh_port: 2222 },
        { name: "worker1", ip: "172.16.119.11", ssh_port: 2200 },
        { name: "worker2", ip: "172.16.119.12", ssh_port: 2201 }
    ]

    nodes.each do |node|
        config.vm.define node[:name] do |node_config|
            node_config.vm.hostname = node[:name]

            # `vagrant ssh` passe toujours par le port SSH redirigé sur 127.0.0.1,
            # avec un port fixe par VM (pratique pour Termius). Ansible, lui,
            # se connecte directement à l'IP 172.16.119.x sur le port 22.
            node_config.vm.network "forwarded_port", guest: 22, host: node[:ssh_port], id: "ssh"
            node_config.ssh.host = "127.0.0.1"
            node_config.ssh.port = node[:ssh_port]

            node_config.vm.provider "vmware_desktop" do |v|
                v.memory = node[:name] == "master1" ? 4096 : 2048
                v.cpus = 2
            end

            node_config.vm.provision "shell", inline: <<-SHELL
                IFACE=$(ip -o link show | awk -F': ' '$2 ~ /^e(th|ns|np)/ && $2 !~ /lo/ {print $2; exit}')
                ip addr add #{node[:ip]}/24 dev $IFACE 2>/dev/null || true

                cat > /etc/systemd/system/static-alias.service <<EOF
[Unit]
Description=Assign static IP alias
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/sbin/ip addr add #{node[:ip]}/24 dev $IFACE
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF
                systemctl daemon-reload
                systemctl enable static-alias.service
            SHELL
        end
    end
end
