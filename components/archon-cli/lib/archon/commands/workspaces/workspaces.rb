require_relative '../../shared/command_line'
require_relative 'herdr/workspaces'
require_relative 'tmux/workspaces'
require_relative 'visual_studio_code/visual_studio_code'

module Archon
  module Workspaces
    COMMAND = {
      name: 'workspaces', aliases: ['w'], summary: 'Manage Herdr, tmux, or VS Code workspaces',
      help: {
        usage: ['archon workspaces list', 'archon workspaces <backend> <kill|restart|start|stop> [options]'],
        notes: <<~TEXT.chomp
          Choose a backend explicitly for kill, restart, start, or stop. There is no default.
          Use archon workspaces list --help for listing options.
          Use archon workspaces <backend> --help for backend options.
        TEXT
      },
      errors: { missing: "Missing workspace backend.\n\n%<help>s", unknown: "Unknown workspace backend: %<word>s\n\n%<help>s" },
      entry: ->(arguments, _) { Workspaces.run_workspaces(arguments) },
      commands: [
        WorkspacesHerdr::COMMAND,
        { name: 'list', summary: 'List available projects without a backend',
          help: {
            usage: ['archon workspaces list [options]'],
            description: <<~TEXT.chomp
              Lists ~/projects/personal and the project directories under ~/projects/cloned, ~/projects/personal, and ~/projects/personal/<owner>.
              No backend or running workspace session is required.
            TEXT
          },
          errors: { arguments: "Invalid workspace list options: %<all>s\n\n%<help>s" },
          help_words: CommandLine::HELP_WORDS, run: ->(_, context) { Workspaces.list_projects(context[:home]) } },
        WorkspacesTmux::COMMAND,
        VisualStudioCode::COMMAND
      ]
    }.freeze

    def run_workspaces(arguments, home: Dir.home)
      CommandLine.run(COMMAND, arguments, { home: home })
    end

    def list_projects(home)
      projects = WorkspaceProjects.discover_projects(home)
      puts 'No projects found under ~/projects/cloned or ~/projects/personal.' if projects.empty?
      projects.each { |directory| puts directory.sub(/\A#{Regexp.escape(home)}\//, '~/') }
      0
    rescue SystemCallError => error
      warn "Could not list workspace projects: #{error.message}"
      1
    end
  end
end
