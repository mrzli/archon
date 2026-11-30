require_relative '../../shared/command_line'
require_relative 'layout'

module Archon
  module Workspaces
    extend self

    AI_OPTION = {
      names: ['--ai'], value: '<tool>', values: AI_COMMANDS.keys,
      summary: "AI tool for start and restart: #{AI_COMMANDS.keys.join(' or ')} (default: #{DEFAULT_AI})"
    }.freeze

    ACTION_NOTES = <<~TEXT.chomp.freeze
      Start chooses which projects are open in an interactive checklist. When workspaces
      are running it starts from the open projects, otherwise from the remembered
      selection. It launches what is needed, opens newly checked projects, and closes
      unchecked ones after you confirm. Workspaces that Archon did not create are left alone.
      Restart stops, then starts the remembered selection without the checklist.
      Each project has a shell and the selected AI tool.
    TEXT

    # The actions have no run: the backend's entry runs them through parse_arguments,
    # because they share one body.
    BACKEND_ACTIONS = [
      { name: 'kill' }, { name: 'restart', options: [AI_OPTION] }, { name: 'start', options: [AI_OPTION] }, { name: 'stop' }
    ].freeze

    # Describes a backend whose actions are kill, restart, start, and stop.
    def backend_command(name, aliases:, summary:, notes:, entry:)
      {
        name: name, aliases: aliases, summary: summary,
        help: {
          usage: ["archon workspaces #{name} <#{CommandLine.command_names(BACKEND_ACTIONS).join('|')}> [options]"],
          help_option: 'Show this help', notes: "#{ACTION_NOTES}\n\n#{notes}"
        },
        errors: {
          missing: "Missing workspace action.\n\n%<help>s", unknown: "Unknown workspace action: %<word>s\n\n%<help>s",
          arguments: "Invalid workspace options: %<all>s\n\n%<help>s"
        },
        entry: entry,
        commands: BACKEND_ACTIONS
      }.freeze
    end
  end
end
