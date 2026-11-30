require_relative '../../../shared/command_line'

module Archon
  module Libraries
    # A subcommand of projects, whose usage errors it inherits.
    COMMAND = {
      name: 'libs', summary: 'Build or graph local @mrzli-jslib/* packages',
      help: {
        usage: ['archon projects libs <command>'],
        notes: <<~TEXT.chomp
          Packages are the repositories in ~/projects/personal/mrzli-jslib,
          except those whose names start with a dot.
          Use archon projects sync to clone and update them.
        TEXT
      },
      errors: { missing: "Missing libs command.\n%<help>s", unknown: "Unknown libs command: %<word>s\n%<help>s" },
      commands: [
        { name: 'build', summary: 'Build local @mrzli-jslib/* packages in dependency order',
          help: {
            usage: ['archon projects libs build [options]'],
            description: <<~TEXT.chomp,
              Build local @mrzli-jslib/* packages in dependency order.

              Installs from each frozen Bun lockfile without running lifecycle scripts.
            TEXT
            help_option: 'Show help for this command'
          },
          help_words: CommandLine::HELP_FLAGS, run: ->(_, context) { Libraries.run_packages('build', Libraries.packages_root(context[:home])) } },
        { name: 'graph', summary: 'Show dependencies between local @mrzli-jslib/* packages',
          help: {
            usage: ['archon projects libs graph [options]'],
            description: <<~TEXT.chomp,
              Show dependencies between local @mrzli-jslib/* packages.

              Local package dependencies must use the file: protocol.
            TEXT
            help_option: 'Show help for this command'
          },
          help_words: CommandLine::HELP_FLAGS, run: ->(_, context) { Libraries.run_packages('graph', Libraries.packages_root(context[:home])) } },
        { name: 'help', aliases: CommandLine::HELP_FLAGS, summary: 'Show libs help or command-specific help', kind: :help, target: true,
          help: { usage: ['archon projects libs help [command]'], description: 'Show libs help or detailed help for one libs command.' },
          errors: { arguments: "Unexpected help argument: %<first>s\n%<help>s" } }
      ]
    }.freeze
  end
end
