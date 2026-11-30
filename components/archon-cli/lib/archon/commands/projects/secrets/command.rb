require_relative '../../../shared/command_line'

module Archon
  module Secrets
    # A subcommand of projects, whose usage errors it inherits.
    COMMAND = {
      name: 'secrets', summary: 'Generate .env files from a central secrets store',
      help: {
        usage: ['archon projects secrets <command>'],
        notes: 'The store is ${XDG_DATA_HOME:-~/.local/share}/archon/secrets/secrets.env.'
      },
      errors: { missing: "Missing secrets command.\n%<help>s", unknown: "Unknown secrets command: %<word>s\n%<help>s" },
      commands: [
        { name: 'init', summary: 'Create the secrets store or add missing secret names',
          help: {
            usage: ['archon projects secrets init [options]'],
            description: <<~TEXT.chomp,
              Create the secrets store, or add secret names missing from it.

              Existing entries and values are never changed.
            TEXT
            help_option: 'Show help for this command'
          },
          help_words: CommandLine::HELP_FLAGS,
          run: ->(_, context) { Secrets.init_store(Secrets.store_path(context[:home], context[:data_home])) } },
        { name: 'sync', summary: 'Render .env*.template files into .env* files',
          help: {
            usage: ['archon projects secrets sync [options]'],
            description: "Render each repository's .env*.template files into gitignored .env* files.",
            help_option: 'Show help for this command'
          },
          help_words: CommandLine::HELP_FLAGS,
          run: lambda do |_, context|
            Secrets.sync_templates(Secrets.store_path(context[:home], context[:data_home]), File.expand_path('projects/personal', context[:home]))
          end },
        { name: 'help', aliases: CommandLine::HELP_FLAGS, summary: 'Show secrets help or command-specific help', kind: :help, target: true,
          help: { usage: ['archon projects secrets help [command]'], description: 'Show secrets help or detailed help for one secrets command.' },
          errors: { arguments: "Unexpected help argument: %<first>s\n%<help>s" } }
      ]
    }.freeze
  end
end
