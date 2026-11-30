require_relative 'test_helpers'
require_relative '../lib/archon/shared/command_line'

CommandLine = Archon::CommandLine

def example_tree(calls = [])
  record = ->(name) { ->(options, context) { calls << [name, options, context]; 0 } }
  ai = { names: ['--ai'], value: '<tool>', values: %w[claude codex], summary: 'AI tool' }
  {
    name: 'tool',
    help: { usage: ['tool <command>'], notes: 'Notes.' },
    errors: { missing: "Missing command.\n\n%<help>s", unknown: "Unknown command: %<word>s\n\n%<help>s" },
    commands: [
      { name: 'battery', summary: 'unused',
        commands: [
          { name: 'conservation', commands: [
            { name: 'off', summary: 'Turn off', help_words: CommandLine::HELP_FLAGS, run: record.call('off') },
            { name: 'on', summary: 'Turn on', help_words: CommandLine::HELP_FLAGS, run: record.call('on') },
            { name: 'unlisted', run: record.call('unlisted') }
          ] },
          { name: 'status', summary: "Show status\nover two lines", help_words: CommandLine::HELP_FLAGS, run: record.call('status') }
        ] },
      { name: 'delegate', aliases: ['d'], summary: 'Hand over', help: { usage: ['tool delegate'] },
        entry: ->(arguments, context) { calls << [:entry, arguments, context]; 5 } },
      { name: 'group', aliases: %w[g grp], summary: 'A group',
        help: { usage: ['tool group <command>'], description: 'Group description.' },
        errors: { arguments: "Unexpected %<name>s option: %<first>s (%<all>s)\n%<help>s" },
        commands: [
          { name: 'start', summary: 'Start', options: [ai], run: record.call('start') },
          { name: 'status', summary: 'Status', help: { usage: ['tool group status'], help_option: 'Show help' },
            help_words: CommandLine::HELP_FLAGS,
            options: [{ names: %w[-n --dry-run], summary: 'Dry run' }, { names: ['--fetch'], summary: 'Fetch' }],
            run: record.call('group status') },
          { name: 'help', aliases: %w[-h --help], summary: 'Show help', kind: :help, target: true,
            help: { usage: ['tool group help [command]'] },
            errors: { arguments: "Unexpected help argument: %<first>s\n%<help>s" } }
        ] },
      { name: 'help', aliases: %w[h -h --help], summary: 'Show this help', kind: :help,
        errors: { arguments: "Unexpected help argument: %<first>s\n\n%<help>s" } },
      { name: '__secret', hidden: true, help_words: [], run: record.call('secret') }
    ]
  }
end

EXAMPLE_HELP = <<~TEXT.chomp
  Usage: tool <command>

  Commands:
    battery conservation off  Turn off
    battery conservation on   Turn on
    battery status            Show status
                              over two lines
    delegate (d)              Hand over
    group (g, grp)            A group
    help (h)                  Show this help

  Notes.
TEXT

GROUP_HELP = <<~TEXT.chomp
  Usage: tool group <command>

  Group description.

  Commands:
    start   Start
    status  Status
    help    Show help

  Options:
    --ai <tool>  AI tool
TEXT

def resolve(arguments)
  CommandLine.resolve(example_tree, arguments)
end

test('help text lists commands, expands groups without their own help, and documents options') do
  equal EXAMPLE_HELP, CommandLine.help_text(example_tree)
  group = example_tree.fetch(:commands).find { |node| node[:name] == 'group' }
  equal GROUP_HELP, CommandLine.help_text(group)
  status = group.fetch(:commands)[1]
  equal "Usage: tool group status\n\nOptions:\n  -n, --dry-run  Dry run\n  --fetch        Fetch\n  -h, --help     Show help",
        CommandLine.help_text(status)
end

test('routing follows names and aliases to a command with parsed options') do
  node = ->(result) { result.fetch(:node).fetch(:name) }
  equal 'status', node.call(resolve(%w[battery status]))
  equal({}, resolve(%w[battery status])[:options])
  equal({ '--ai' => 'codex' }, resolve(%w[grp start --ai codex])[:options])
  equal({ '--dry-run' => true, '--fetch' => true }, resolve(%w[g status --fetch -n])[:options])
  equal '__secret', node.call(resolve(['__secret']))
  equal ['delegate', %w[x -h]], resolve(%w[d x -h]).then { |result| [node.call(result), result.fetch(:arguments)] }
end

test('help words, help commands, and help targets show the nearest help') do
  group = example_tree.fetch(:commands).find { |node| node[:name] == 'group' }
  [[], %w[help], %w[-h], %w[--help], %w[h], %w[battery help], %w[battery conservation -h], %w[battery status -h],
   %w[battery conservation on --help]].each do |prefix|
    equal({ output: EXAMPLE_HELP }, resolve(prefix.empty? ? ['help'] : prefix))
  end
  [%w[group -h], %w[group help], %w[g --help]].each { |arguments| equal({ output: GROUP_HELP }, resolve(arguments)) }
  help_of_help = CommandLine.help_text(group.fetch(:commands).last)
  [%w[group help help], %w[group help -h], %w[group -h --help]].each do |arguments|
    equal({ output: help_of_help }, resolve(arguments))
  end
  equal({ output: CommandLine.help_text(group.fetch(:commands)[1]) }, resolve(%w[group help status]))
  equal({ output: CommandLine.help_text(group.fetch(:commands)[1]) }, resolve(%w[group status -h]))
  equal({ output: GROUP_HELP }, resolve(%w[group help start]))
end

test('usage errors use the nearest template with the nearest help') do
  equal({ error: "Missing command.\n\n#{EXAMPLE_HELP}" }, resolve([]))
  equal({ error: "Unknown command: x\n\n#{EXAMPLE_HELP}" }, resolve(['x']))
  equal({ error: "Unknown command: x\n\n#{EXAMPLE_HELP}" }, resolve(%w[battery conservation x]))
  equal({ error: "Missing command.\n\n#{EXAMPLE_HELP}" }, resolve(%w[battery conservation]))
  equal({ error: "Unexpected help argument: x\n\n#{EXAMPLE_HELP}" }, resolve(%w[-h x]))
  equal({ error: "Unexpected start option: --ai (--ai x)\n#{GROUP_HELP}" }, resolve(%w[group start --ai x]))
  equal({ error: "Unexpected start option: --ai (--ai)\n#{GROUP_HELP}" }, resolve(%w[group start --ai]))
  equal({ error: "Unexpected start option: --ai (--ai codex --ai claude)\n#{GROUP_HELP}" },
        resolve(%w[group start --ai codex --ai claude]))
  equal({ error: "Unexpected start option: -h (-h)\n#{GROUP_HELP}" }, resolve(%w[group start -h]))
  status_help = CommandLine.help_text(example_tree.fetch(:commands)[2].fetch(:commands)[1])
  equal({ error: "Unexpected status option: --fetch (--fetch --fetch)\n#{status_help}" }, resolve(%w[group status --fetch --fetch]))
  equal({ error: "Unexpected status option: help (help)\n#{status_help}" }, resolve(%w[group status help]))
  help_of_help = CommandLine.help_text(example_tree.fetch(:commands)[2].fetch(:commands).last)
  equal({ error: "Unknown command: x\n\n#{help_of_help}" }, resolve(%w[group help x]))
  equal({ error: "Unexpected help argument: y\n#{help_of_help}" }, resolve(%w[group help x y]))
  raises(/No arguments usage error for status/) { resolve(%w[battery status extra]) }
end

test('run prints help and usage errors and dispatches entries and commands with the context') do
  calls = []
  tree = example_tree(calls)
  status, output, error = capture { CommandLine.run(tree, %w[g start --ai claude], :context) }
  equal [0, '', ''], [status, output, error]
  equal [['start', { '--ai' => 'claude' }, :context]], calls
  calls.clear
  equal 5, capture { CommandLine.run(tree, %w[d anything], :context) }.first
  equal [[:entry, ['anything'], :context]], calls
  equal [0, "#{EXAMPLE_HELP}\n", ''], capture { CommandLine.run(tree, ['-h'], nil) }
  equal [2, '', "Unknown command: x\n\n#{EXAMPLE_HELP}\n"], capture { CommandLine.run(tree, ['x'], nil) }
end

test('a start node with an entry is parsed rather than handed over') do
  calls = []
  leaf = { name: 'setup', help: { usage: ['setup'] }, help_words: CommandLine::HELP_WORDS,
           errors: { arguments: "Unexpected argument: %<first>s\n\n%<help>s" },
           entry: ->(*) { raise 'must not hand over' }, run: ->(options, _) { calls << options; 3 } }
  equal 3, CommandLine.run(leaf, [], nil)
  equal [{}], calls
  equal({ output: 'Usage: setup' }, CommandLine.resolve(leaf, ['help']))
  equal({ error: "Unexpected argument: x\n\nUsage: setup" }, CommandLine.resolve(leaf, %w[x y]))
end

test('completions offer whole matching choices, with dash words only after a dash') do
  complete = ->(*words) { CommandLine.completions(example_tree, words) }
  equal %w[battery delegate d group g grp help h], complete.call('')
  equal %w[g group grp], complete.call('g').sort
  equal %w[-h --help], complete.call('-')
  equal %w[conservation status help], complete.call('battery', '')
  equal %w[off on], complete.call('battery', 'conservation', 'o')
  equal %w[off on unlisted help], complete.call('battery', 'conservation', '')
  equal %w[start status help], complete.call('grp', '')
  equal %w[--ai], complete.call('grp', 'start', '-')
  equal [], complete.call('grp', 'start', '')
  equal %w[claude codex], complete.call('grp', 'start', '--ai', '')
  equal %w[codex], complete.call('grp', 'start', '--ai', 'co')
  equal [], complete.call('grp', 'start', '--ai', 'codex', '')
  equal %w[-n --dry-run --fetch -h --help], complete.call('g', 'status', '-')
  equal %w[--fetch], complete.call('g', 'status', '-n', '--')
  equal [], complete.call('g', 'status', '--dry-run', '-n')
  equal %w[start status help], complete.call('g', 'help', '')
  equal %w[-h --help], complete.call('g', 'help', '-')
  equal [], complete.call('g', 'help', 'start', '')
  equal [], complete.call('help', '')
  equal [], complete.call('-h', '')
  equal [], complete.call('unknown', '')
  equal [], complete.call('grp', 'start', '--ai', 'x', '')
  equal [], complete.call('__secret', '')
  equal [], complete.call('__')
  equal [], complete.call
end

test('command names leave out hidden commands') do
  equal %w[battery delegate group help], CommandLine.command_names(example_tree.fetch(:commands))
end

test('completions print the words format, or nothing with status 1') do
  equal [0, "words\nclaude\ncodex\n", ''], capture { CommandLine.print_completions(example_tree, ['g', 'start', '--ai', '']) }
  equal [1, '', ''], capture { CommandLine.print_completions(example_tree, %w[unknown x]) }
end
