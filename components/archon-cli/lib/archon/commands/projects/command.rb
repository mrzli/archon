require_relative '../../shared/command_line'
require_relative 'secrets/command'

module Archon
  module Projects
    HELP_OPTION = 'Show help for this command'
    DRY_RUN = { names: %w[-n --dry-run], summary: 'List repositories without deleting them' }.freeze

    COMMAND = {
      name: 'projects', aliases: ['p'], summary: 'Manage personal project repositories',
      help: {
        usage: ['archon projects <command>'],
        notes: 'Run "archon projects help <command>" for detailed command help.'
      },
      errors: {
        missing: "Missing command.\n%<help>s", unknown: "Unknown command: %<word>s\n%<help>s",
        arguments: "Unexpected %<name>s option: %<first>s\n%<help>s"
      },
      entry: ->(arguments, _) { Projects.run_projects(arguments) },
      commands: [
        { name: 'delete', summary: 'Delete all local repositories inside personal',
          help: { usage: ['archon projects delete [options]'], description: 'Permanently delete every local <owner>/<repository>.',
                  help_option: HELP_OPTION },
          help_words: CommandLine::HELP_FLAGS, options: [DRY_RUN],
          run: ->(options, context) { Projects.delete_repositories('delete', dry_run: options.key?('--dry-run'), root: context[:root], required_root: context[:required_root]) } },
        { name: 'local', summary: 'Print the path of every local repository',
          help: { usage: ['archon projects local [options]'],
                  description: 'Print the absolute path of every local <owner>/<repository>, one per line, for scripts.',
                  help_option: HELP_OPTION },
          help_words: CommandLine::HELP_FLAGS, run: ->(_, context) { Projects.list_local(context[:root]) } },
        { name: 'meta', summary: 'Link meta repository root entries into owner folders',
          help: { usage: ['archon projects meta [options]'],
                  description: <<~TEXT.chomp,
                    Link each top-level entry of <owner>/.meta/root/ into the owner folder.

                    Creates missing links, repairs and removes links into .meta/root/, and
                    reports other files in the way without replacing them. Works locally;
                    "sync" runs the same step after updating repositories.
                  TEXT
                  help_option: HELP_OPTION },
          help_words: CommandLine::HELP_FLAGS,
          options: [{ names: %w[-n --dry-run], summary: 'List link changes without making them' }],
          run: ->(options, context) { Projects.link_meta_roots(context[:root], dry_run: options.key?('--dry-run')) } },
        { name: 'prune', summary: 'Delete local repositories that no longer exist remotely',
          help: { usage: ['archon projects prune [options]'], description: 'Delete local repositories that no longer exist remotely.',
                  help_option: HELP_OPTION },
          help_words: CommandLine::HELP_FLAGS, options: [DRY_RUN],
          run: ->(options, context) { Projects.delete_repositories('prune', dry_run: options.key?('--dry-run'), root: context[:root], required_root: context[:required_root]) } },
        { name: 'refresh-list', summary: 'Regenerate and push the repository list in mrzli/repos',
          help: { usage: ['archon projects refresh-list [options]'],
                  description: <<~TEXT.chomp,
                    Regenerate the repository list in mrzli/repos, then commit and push it.

                    Runs "npm run refresh" in that repository, which defines the steps.
                  TEXT
                  help_option: HELP_OPTION },
          help_words: CommandLine::HELP_FLAGS, run: ->(_, context) { Projects.refresh_list(context[:root]) } },
        { name: 'remote', summary: 'List included repositories owned by the GitHub user',
          help: { usage: ['archon projects remote [options]'],
                  description: 'List included repositories owned by the authenticated GitHub user.', help_option: HELP_OPTION },
          help_words: CommandLine::HELP_FLAGS, run: ->(_, _) { Projects.list_remote } },
        Secrets::COMMAND,
        { name: 'status', summary: 'Show concise local Git status for every repository',
          help: { usage: ['archon projects status [options]'], description: 'Show concise local Git status for every owner/repository.',
                  help_option: HELP_OPTION },
          help_words: CommandLine::HELP_FLAGS,
          options: [{ names: ['--fetch'], summary: 'Fetch and prune all remotes before showing status' }],
          run: ->(options, context) { Projects.show_status(context[:root], fetch: options.key?('--fetch')) } },
        { name: 'sync', summary: 'Update existing repositories and clone missing repositories',
          help: { usage: ['archon projects sync [options]'],
                  description: <<~TEXT.chomp,
                    Update existing local repositories and clone missing remote repositories,
                    then link meta repository entries into owner folders as "meta" does.
                  TEXT
                  help_option: HELP_OPTION },
          help_words: CommandLine::HELP_FLAGS, run: ->(_, context) { Projects.sync_all(context[:root]) } },
        { name: 'help', aliases: CommandLine::HELP_FLAGS, summary: 'Show global or command-specific help', kind: :help, target: true,
          help: { usage: ['archon projects help [command]'], description: 'Show global help or detailed help for one command.' },
          errors: { arguments: "Unexpected help argument: %<first>s\n%<help>s" } }
      ]
    }.freeze
  end
end
