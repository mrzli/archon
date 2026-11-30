require_relative '../../shared/command_line'
require_relative '../../shared/process'

module Archon
  module Setup
    extend self

    # The Archon checkout that setup runs from, relative to the home directory.
    REPOSITORY = 'projects/personal/mrzli/archon'
    COMMAND = {
      name: 'setup', summary: 'Run Archon setup from any directory',
      help: {
        usage: ['archon setup'],
        description: <<~TEXT.chomp
          Run Archon setup from ~/#{REPOSITORY}. Works from any directory.
          Running agent sessions keep their configuration; use archon agents reload to restart them as well.
        TEXT
      },
      errors: { arguments: "Unexpected argument: %<first>s\n\n%<help>s" },
      help_words: CommandLine::HELP_WORDS,
      entry: ->(arguments, _) { Setup.run_setup(arguments) },
      run: ->(_, context) { Setup.setup(**context) }
    }.freeze

    def run_setup(arguments, home: Dir.home, run: Shared.method(:run_process))
      CommandLine.run(COMMAND, arguments, { home: home, run: run })
    end

    def setup(home:, run:)
      script = File.join(home, REPOSITORY, 'setup.sh')
      raise "Archon setup not found: #{script}" unless File.file?(script)
      result = run.call(script, [], stdio: :inherit)
      raise result[:error] if result[:error]
      raise "setup was terminated by #{result[:signal]}" if result[:signal]
      raise "setup exited with status #{result[:status]}" unless result[:status] == 0
      0
    rescue StandardError => error
      warn "Setup failed: #{error.message}"
      1
    end
  end
end
