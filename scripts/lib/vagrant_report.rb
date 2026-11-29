#!/usr/bin/env ruby
# frozen_string_literal: true

# Reads a Vagrantfile and prints what it would configure, for `./scripts/setup.sh vagrant config`.
# The Vagrantfile is evaluated against a recording stand-in of the Vagrant DSL, so loops and values such as
# "192.168.56.20#{i}" come out resolved. No VM is created or touched and Vagrant itself is not needed.
# The Vagrantfile's own requirements still apply (SSH_USER / SSH_KEY from .env).
#
# Usage: ruby vagrant_report.rb <Vagrantfile>
# Output, tab separated:
#   MACHINE  name  box  cpus  memory  private_ip  ssh_host_port  auto_correct  ssh_user
#   SHELL    one line of an inline provisioning script
#   TRIGGER  when  command lines joined with "; "

# Records every setting and call made on it
class Recorder
  attr_reader :settings, :calls, :children

  def initialize
    @settings = {}
    @calls = []
    @children = {}
  end

  def method_missing(name, *args, **options, &block)
    key = name.to_s
    return @settings[key.chomp('=')] = args.first if key.end_with?('=')

    if args.empty? && options.empty? && !block
      return @settings.key?(key) ? @settings[key] : (@children[key] ||= Recorder.new)
    end

    node = block ? Recorder.new : nil
    @calls << [key, args, options, node]
    block.call(node) if block
    node
  end

  def respond_to_missing?(_name, _include_private = false)
    true
  end

  def child(name)
    @children[name] || Recorder.new
  end
end

# Stand-in for the top-level Vagrant module
module Vagrant
  @roots = []

  class << self
    attr_reader :roots

    def configure(_version)
      root = Recorder.new
      yield root
      @roots << root
    end

    def require_version(*) end

    def has_plugin?(*)
      false
    end
  end
end

# Never print key material: the Vagrantfile inlines the public key into one of its scripts
def hide_keys(line)
  line.gsub(%r{(ssh-(rsa|ed25519)|ecdsa-sha2-\S+) [A-Za-z0-9+/=]+( [^"']+)?}, '<your SSH_KEY.pub>')
end

def script_lines(inline)
  inline.to_s.lines.map(&:strip).reject(&:empty?).map { |l| hide_keys(l) }
end

def report_machine(name, node)
  vm = node.child('vm')
  private_ip = ''
  ssh_port = ''
  auto_correct = ''
  cpus = ''
  memory = ''
  vm.calls.each do |call, args, options, block_node|
    if call == 'network' && args[0].to_s == 'private_network'
      private_ip = options[:ip].to_s
    elsif call == 'network' && args[0].to_s == 'forwarded_port' && options[:id].to_s == 'ssh'
      ssh_port = options[:host].to_s
      auto_correct = options[:auto_correct] ? 'yes' : 'no'
    elsif call == 'provider' && block_node
      cpus = block_node.settings['cpus'].to_s
      memory = block_node.settings['memory'].to_s
    end
  end
  user = node.child('ssh').settings['username'].to_s
  puts ['MACHINE', name, vm.settings['box'], cpus, memory, private_ip, ssh_port, auto_correct, user].join("\t")
end

def report_global(root)
  root.child('vm').calls.each do |call, args, options, _node|
    script_lines(options[:inline]).each { |l| puts "SHELL\t#{l}" } if call == 'provision' && args[0].to_s == 'shell'
  end
  root.child('trigger').calls.each do |call, args, _options, node|
    command = node ? node.settings['run_remote'].to_h[:inline] : nil
    puts ['TRIGGER', "#{call} #{args.join(', ')}", script_lines(command).join('; ')].join("\t")
  end
end

if __FILE__ == $PROGRAM_NAME
  path = ARGV.fetch(0) { abort 'usage: ruby vagrant_report.rb <Vagrantfile>' }
  begin
    load File.expand_path(path)
  rescue Errno::ENOENT => e
    puts "The Vagrantfile needs a file that does not exist: #{e.message}"
    exit 1
  end
  Vagrant.roots.each do |root|
    root.child('vm').calls.each do |call, args, _options, node|
      report_machine(args[0].to_s, node) if call == 'define' && node
    end
    report_global(root)
  end
end
