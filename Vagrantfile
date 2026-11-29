# VM settings per role: CPUs, memory in MB, and the box (image). Change them here, or from the CLI:
#   ./scripts/setup.sh vagrant config                                          # show what will be created
#   ./scripts/setup.sh vagrant config set <master|master-join|worker> --cpus N --memory MB --box NAME
# Each role is one row: `master` is the static control-plane the others join. Raise memory to prevent "Error 137".
# An existing VM picks up CPUs and memory on `vagrant reload`; a new box needs `vagrant destroy` and `up`.
# Boxes must be installed (`vagrant box list`, `vagrant box add`). Keep one role per line: the CLI edits these lines.
VM_SIZES = {
  "master"      => { cpus: 3, memory: 3072, box: "ubuntu/jammy64" }, # k8s-master-machine
  "master-join" => { cpus: 2, memory: 2048, box: "ubuntu/jammy64" }, # k8s-master-machine-1 and -2
  "worker"      => { cpus: 1, memory: 1024, box: "ubuntu/jammy64" }, # k8s-worker-machine-1 to -3
}.freeze

Vagrant.configure("2") do |config|
  # # Handle multiple machine in one block of Vagrantfile
  # # https://developer.hashicorp.com/vagrant/docs/multi-machine
  config.vm.define "k8s-master-machine", primary: true do |config|
    config.vm.box = VM_SIZES["master"][:box]
    config.vm.hostname = "k8s-master-machine"
    config.vm.communicator = "ssh"
    # Default enable 2222 for ssh communication (Add id: "ssh" to disable default)
    # https://realguess.net/2015/10/06/overriding-the-default-forwarded-ssh-port-in-vagrant/
    config.vm.network "forwarded_port", guest: 22, host: 6996, protocol: "tcp", id: "ssh", host_ip: "127.0.0.1"
    # Add the bridge network for let these machines can communicate each others
    # With Linux, Private Network will set by default in range: 192.168.56.0/21 (192.168.56.1 - 192.168.63.255)
    # Read more the documentation at: https://www.virtualbox.org/manual/ch06.html#network_hostonly 
    config.vm.network "private_network", ip: "192.168.56.99"
    config.ssh.username = ENV["SSH_USER"]
    config.ssh.port = 6996
    config.ssh.guest_port = 22

    # # Disable to generate a key pair inside .vargrant directory, use insecure_private_keys
    # # instead of using private_key at .vagrant.d directory of current user
    # config.ssh.insert_key = false

    # # Add the public key to authorized_keys for ssh access with custom key pair (NOTE: override the existing, fail to ssh by vagrant)
    # config.vm.provision "file", source: "~/.ssh/vmbox.pub", destination: "/home/vagrant/.ssh/authorized_keys"

    # Forward the ssh agent to let the machine can use the ssh key of current user for access other machines
    # If true, agent forwarding over SSH connections is enabled. Defaults to false.
    # Read more at: https://stackoverflow.com/questions/11955525/how-to-use-ssh-agent-forwarding-with-vagrant-ssh
    config.ssh.forward_agent = true

    config.vm.provider "virtualbox" do |config|
      config.name = "k8s-master-machine"
      # Sizes and box come from VM_SIZES at the top of this file
      config.memory = VM_SIZES["master"][:memory]
      config.cpus = VM_SIZES["master"][:cpus]
    end

    # # Resize disk for primary storage
    # # Documentation: https://developer.hashicorp.com/vagrant/docs/disks/usage#resizing-your-primary-disk
    # config.vm.disk :disk, size: "50GB", primary: true
    # # Add one more disk 10GB for node, if you require more disk space for testing
    # # Documentation: https://developer.hashicorp.com/vagrant/docs/disks/usage#attaching-new-hard-disks
    # config.vm.disk :disk, size: "10GB", name: "extra-disk-master"
  end

  # Use to loop over VM definition
  # Documentation: https://developer.hashicorp.com/vagrant/docs/vagrantfile/tips#loop-over-vm-definitions
  # Use can use `up` with regex to numberic the machines what you want to provisioning
  # Example: vagrant up "/k8s-master-machine-[1-2]/" --provider=virtualbox
  (1..2).each do |i|
    config.vm.define "k8s-master-machine-#{i}" do |config|
      config.vm.box = VM_SIZES["master-join"][:box]
      config.vm.hostname = "k8s-master-machine-#{i}"
      config.vm.communicator = "ssh"
      # Default enable 2222 for ssh communication (Add id: "ssh" to disable default)
      # https://realguess.net/2015/10/06/overriding-the-default-forwarded-ssh-port-in-vagrant/
      # For prevent collisions, use `auto_correct` and `unsable_port_parameter` to guide the port to new one
      config.vm.network "forwarded_port", guest: 22, host: 9696, protocol: "tcp", id: "ssh", host_ip: "127.0.0.1", auto_correct: true
      # Add the bridge network for let these machines can communicate each others
      # With Linux, Private Network will set by default in range: 192.168.56.0/21 (192.168.56.1 - 192.168.63.255)
      # Read more the documentation at: https://www.virtualbox.org/manual/ch06.html#network_hostonly 
      config.vm.network "private_network", ip: "192.168.56.20#{i}"
      config.vm.usable_port_range = 9696..9697
      config.vm.box_check_update = false
      config.ssh.username = ENV["SSH_USER"]
      config.ssh.guest_port = 22

      # # Disable to generate a key pair inside .vargrant directory, use insecure_private_keys
      # # instead of using private_key at .vagrant.d directory of current user
      # config.ssh.insert_key = false

      # # Add the public key to authorized_keys for ssh access with custom key pair (NOTE: override the existing, fail to ssh by vagrant)
      # config.vm.provision "file", source: "~/.ssh/vmbox.pub", destination: "/home/vagrant/.ssh/authorized_keys"

      # Forward the ssh agent to let the machine can use the ssh key of current user for access other machines
      # If true, agent forwarding over SSH connections is enabled. Defaults to false.
      # Read more at: https://stackoverflow.com/questions/11955525/how-to-use-ssh-agent-forwarding-with-vagrant-ssh
      config.ssh.forward_agent = true

      config.vm.provider "virtualbox" do |config|
        config.name = "k8s-master-machine-#{i}"
        config.memory = VM_SIZES["master-join"][:memory]
        config.cpus = VM_SIZES["master-join"][:cpus]
      end

      # # Resize disk for primary storage
      # # Documentation: https://developer.hashicorp.com/vagrant/docs/disks/usage#resizing-your-primary-disk
      # config.vm.disk :disk, size: "50GB", primary: true
      # # Add one more disk 10GB for node, if you require more disk space for testing
      # # Documentation: https://developer.hashicorp.com/vagrant/docs/disks/usage#attaching-new-hard-disks
      # config.vm.disk :disk, size: "10GB", name: "extra-disk-master-#{i}"
    end
  end

  # Use to loop over VM definition
  # Documentation: https://developer.hashicorp.com/vagrant/docs/vagrantfile/tips#loop-over-vm-definitions
  # Use can use `up` with regex to numberic the machines what you want to provisioning
  # Example: vagrant up "/k8s-worker-machine-[1-2]/" --provider=virtualbox
  (1..3).each do |i|
    config.vm.define "k8s-worker-machine-#{i}" do |config|
      config.vm.box = VM_SIZES["worker"][:box]
      config.vm.hostname = "k8s-worker-machine-#{i}"
      config.vm.communicator = "ssh"
      # Default enable 2222 for ssh communication (Add id: "ssh" to disable default)
      # https://realguess.net/2015/10/06/overriding-the-default-forwarded-ssh-port-in-vagrant/
      # For prevent collisions, use `auto_correct` and `unsable_port_parameter` to guide the port to new one
      config.vm.network "forwarded_port", guest: 22, host: 9669, protocol: "tcp", id: "ssh", host_ip: "127.0.0.1", auto_correct: true
      # Add the bridge network for let these machines can communicate each others
      # With Linux, Private Network will set by default in range: 192.168.56.0/21 (192.168.56.1 - 192.168.63.255)
      # Read more the documentation at: https://www.virtualbox.org/manual/ch06.html#network_hostonly 
      config.vm.network "private_network", ip: "192.168.56.10#{i}"
      config.vm.usable_port_range = 9669..9671
      config.vm.box_check_update = false
      config.ssh.username = ENV["SSH_USER"]
      config.ssh.guest_port = 22

      # # Disable to generate a key pair inside .vargrant directory, use insecure_private_keys
      # # instead of using private_key at .vagrant.d directory of current user
      # config.ssh.insert_key = false

      # # Add the public key to authorized_keys for ssh access with custom key pair (NOTE: override the existing, fail to ssh by vagrant)
      # config.vm.provision "file", source: "~/.ssh/vmbox.pub", destination: "/home/vagrant/.ssh/authorized_keys"

      # Forward the ssh agent to let the machine can use the ssh key of current user for access other machines
      # If true, agent forwarding over SSH connections is enabled. Defaults to false.
      # Read more at: https://stackoverflow.com/questions/11955525/how-to-use-ssh-agent-forwarding-with-vagrant-ssh
      config.ssh.forward_agent = true

      config.vm.provider "virtualbox" do |config|
        config.name = "k8s-worker-machine-#{i}"
        config.memory = VM_SIZES["worker"][:memory]
        config.cpus = VM_SIZES["worker"][:cpus]
      end

      # # Resize disk for primary storage
      # # Documentation: https://developer.hashicorp.com/vagrant/docs/disks/usage#resizing-your-primary-disk
      # config.vm.disk :disk, size: "50GB", primary: true
      # # Add one more disk 10GB for node, if you require more disk space for testing
      # # Documentation: https://developer.hashicorp.com/vagrant/docs/disks/usage#attaching-new-hard-disks
      # config.vm.disk :disk, size: "10GB", name: "extra-disk-worker-#{i}"
    end
  end

  # Initialize the shell command to configuration
  # Documentation: https://developer.hashicorp.com/vagrant/docs/provisioning/shell
  $configScript = <<-'SHELL'
  sudo -i
  sudo apt update && sudo apt install curl git -y
  sudo apt install docker.io docker-compose -y
  sudo usermod -aG docker vagrant
  SHELL

  # Reload profile of current user on machine
  $reloadProfile = <<-'SHELL'
  sudo -i
  shutdown -r now
  SHELL

  # Execution the shell script provide
  config.vm.provision "shell", inline: $configScript
  # Add the public key to authorized_keys for ssh access with custom key pair
  # You can generate the key pair with `ssh-keygen -t rsa -b 4096 -C "vmbox" -f ~/.ssh/vmbox`
  # Read more at: https://serverfault.com/questions/491343/how-can-i-move-my-deploy-key-into-vagrant
  # To prevent error not found the key in vagrant
  # Exit with warning in vagrant: https://github.com/hashicorp/vagrant/issues/1026
  if ENV["SSH_KEY"].nil? || ENV["SSH_KEY"].empty?
    puts "SSH_KEY environment variable is not set or empty. Please set it to the name of your SSH key (without the .pub extension)."
    puts "E.g 1: Set SSH_KEY environment variable `export SSH_KEY=vmbox` or `SSH_KEY=vmbox vagrant ...`"
    puts "E.g 2: Run export for .env file by `export $(grep -v '^#' .env | xargs)` to load all environment variables in .env file."
    exit 1
  end
  ssh_pub_key = File.readlines("#{Dir.home}/.ssh/#{ENV["SSH_KEY"]}.pub").first.strip
  config.vm.provision "shell", inline: <<-SHELL
    echo "#{ssh_pub_key}" >> /home/vagrant/.ssh/authorized_keys
  SHELL

  # Configuration auto trigger reload profile in machine after shell
  config.trigger.after :up, :provision do |trigger|
    trigger.info = "Running a after trigger!"
    trigger.run_remote = { inline: $reloadProfile }
    trigger.ignore = [:destroy, :halt]
  end
end