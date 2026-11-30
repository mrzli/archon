require_relative '../../shared/command_line'
require_relative '../../shared/process'
require_relative '../setup/setup'
require_relative 'claude'
require_relative 'codex'

module Archon
  module Agents
    extend self

    COMMANDS = [
      { name: 'help', hidden: true, kind: :help, target: true },
      { name: 'reload', summary: 'Run Archon setup, then restart all agent sessions', help_words: CommandLine::HELP_FLAGS,
        run: ->(_, context) { Agents.reload(setup: context[:setup], run: context[:run]) } },
      { name: 'restart', summary: 'Restart all Claude Code and Codex CLI sessions', help_words: CommandLine::HELP_FLAGS,
        run: ->(_, context) { context[:restart].call } }
    ].freeze
    NAMES = CommandLine.command_names(COMMANDS)
    USAGE_ERROR = "Expected #{NAMES.join(' or ')}.\n\n%<help>s".freeze

    COMMAND = {
      name: 'agents', aliases: ['g'], summary: 'Restart agent sessions, optionally after setup',
      help: {
        usage: ["archon agents <#{NAMES.join('|')}>"],
        notes: <<~TEXT.chomp
          Restart covers agent sessions in running Herdr and tmux sessions.
          Run from a separate shell with agent sessions idle and input boxes empty.
          Claude resumes each session's conversation; Codex resumes the latest one in each directory.
          Each session continues in its existing pane. No selection or confirmation.
        TEXT
      },
      errors: { missing: USAGE_ERROR, unknown: USAGE_ERROR, arguments: USAGE_ERROR },
      entry: ->(arguments, _) { Agents.run_agents(arguments) },
      commands: COMMANDS
    }.freeze

    def run_agents(arguments, restart: method(:restart), setup: Setup.method(:run_setup), run: Shared.method(:run_process))
      CommandLine.run(COMMAND, arguments, { restart: restart, setup: setup, run: run })
    end

    # A failed Claude restart does not prevent the Codex restart; Ctrl+C cancels both.
    def restart(claude: Claude.method(:restart), codex: Codex.method(:restart))
      status = claude.call
      return status if status == 130
      [status, codex.call].max
    end

    def reload(setup:, run:)
      status = setup.call([])
      unless status == 0
        warn 'Agent sessions were not restarted.'
        return status
      end
      # Separates the restart output from setup's.
      puts
      # A new process loads the CLI files that setup just installed.
      result = run.call('archon', %w[agents restart], stdio: :inherit)
      if result[:error]
        warn "Agent restart failed: #{result[:error].message}"
        return 1
      end
      result[:status] || 1
    end
  end
end
