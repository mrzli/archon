require_relative 'layout'

module Archon
  module Workspaces
    ACTION_HELP = <<~TEXT.chomp.freeze
      Usage: archon workspaces <backend> <kill|restart|start|stop> [options]

      Options:
        --ai <tool>    AI tool for start and restart: #{AI_COMMANDS.keys.join(' or ')} (default: #{DEFAULT_AI})
        -h, --help     Show this help

      Start chooses which projects are open in an interactive checklist. When workspaces
      are running it starts from the open projects, otherwise from the remembered
      selection. It launches what is needed, opens newly checked projects, and closes
      unchecked ones after you confirm. Workspaces that Archon did not create are left alone.
      Restart stops, then starts the remembered selection without the checklist.
      Each project has a shell and the selected AI tool.
    TEXT
  end
end
