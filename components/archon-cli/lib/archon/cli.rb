require_relative 'shared/command_line'
require_relative 'commands/admin/admin'
require_relative 'commands/agents/agents'
require_relative 'commands/drives/drives'
require_relative 'commands/migrate/migrate'
require_relative 'commands/projects/projects'
require_relative 'commands/setup/setup'
require_relative 'commands/workspaces/workspaces'

module Archon
  extend self

  COMMAND = {
    name: 'archon',
    help: { usage: ['archon <command> [options]'] },
    errors: { missing: "Missing command.\n\n%<help>s", unknown: "Unknown command: %<word>s\n\n%<help>s" },
    commands: [
      # Shell completion; see docs/shell-completion.md.
      { name: '__complete', hidden: true, entry: ->(words, _) { CommandLine.print_completions(COMMAND, words) } },
      Admin::COMMAND,
      Agents::COMMAND,
      Drives::COMMAND,
      { name: 'help', aliases: %w[h -h --help], summary: 'Show this help', kind: :help,
        errors: { arguments: "Unexpected help argument: %<first>s\n\n%<help>s" } },
      Migrate::COMMAND,
      Projects::COMMAND,
      Setup::COMMAND,
      Workspaces::COMMAND
    ]
  }.freeze

  def main(arguments)
    CommandLine.run(COMMAND, arguments, {})
  end
end
