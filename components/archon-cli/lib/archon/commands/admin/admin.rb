require_relative '../../shared/command_line'
require_relative '../../shared/process'
require_relative 'battery'
require_relative 'github_ssh'

module Archon
  module Admin
    extend self

    USAGE_ERROR = "Expected a battery, github ssh, or voice command.\n\n%<help>s".freeze
    HELP_FLAGS = CommandLine::HELP_FLAGS

    COMMAND = {
      name: 'admin', aliases: ['a'], summary: 'Manage workstation services',
      help: {
        usage: ['archon admin battery status', 'archon admin battery conservation <on|off>',
                'archon admin github ssh <create|test>', 'archon admin voice <start|stop>'],
        notes: <<~TEXT.chomp
          Voice commands preserve model files and login startup settings and need no sudo.
          Battery commands require Lenovo conservation support. No boot service is installed.
        TEXT
      },
      errors: { missing: USAGE_ERROR, unknown: USAGE_ERROR, arguments: USAGE_ERROR },
      entry: ->(arguments, _) { Admin.run_admin(arguments) },
      commands: [
        { name: 'battery', commands: [
          { name: 'conservation', commands: [
            { name: 'off', summary: 'Allow a full battery charge (sudo)', help_words: HELP_FLAGS,
              run: ->(_, context) { Admin.run_battery(%w[conservation off], run: context[:run], sys_root: context[:sys_root]) } },
            { name: 'on', summary: 'Enable Lenovo battery conservation (sudo)', help_words: HELP_FLAGS,
              run: ->(_, context) { Admin.run_battery(%w[conservation on], run: context[:run], sys_root: context[:sys_root]) } }
          ] },
          { name: 'status', summary: 'Show charge, charging state, and conservation', help_words: HELP_FLAGS,
            run: ->(_, context) { Admin.run_battery(%w[status], run: context[:run], sys_root: context[:sys_root]) } }
        ] },
        { name: 'github', commands: [
          { name: 'ssh', commands: [
            { name: 'create', summary: 'Create or reuse the GitHub SSH key and copy its public key', help_words: HELP_FLAGS,
              run: ->(_, context) { Admin.run_github_ssh('create', home: context[:home], run: context[:run]) } },
            { name: 'test', summary: 'Test SSH authentication with GitHub', help_words: HELP_FLAGS,
              run: ->(_, context) { Admin.run_github_ssh('test', home: context[:home], run: context[:run]) } }
          ] }
        ] },
        { name: 'help', hidden: true, kind: :help, target: true },
        { name: 'voice', commands: [
          { name: 'start', summary: 'Start Voxtype dictation and load its configured model', help_words: HELP_FLAGS,
            run: ->(_, context) { Admin.run_voice('start', run: context[:run]) } },
          { name: 'stop', summary: 'Stop Voxtype dictation and release its model memory', help_words: HELP_FLAGS,
            run: ->(_, context) { Admin.run_voice('stop', run: context[:run]) } }
        ] }
      ]
    }.freeze

    def run_admin(arguments, run: Shared.method(:run_process), sys_root: '/sys', home: Dir.home)
      CommandLine.run(COMMAND, arguments, { run: run, sys_root: sys_root, home: home })
    end

    def run_voice(action, run:)
      result = run.call('systemctl', ['--user', action, 'voxtype.service'], stdio: :inherit)
      raise result[:error] if result[:error]
      raise "systemctl was terminated by #{result[:signal]}" if result[:signal]
      raise "systemctl exited with status #{result[:status]}" unless result[:status] == 0

      puts "Voxtype #{action == 'start' ? 'started' : 'stopped'}."
      0
    rescue StandardError => error
      warn "Voice operation failed: #{error.message}"
      1
    end
  end
end
