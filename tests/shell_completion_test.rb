require 'fileutils'
require 'open3'
require 'shellwords'
require 'tmpdir'

# Runs the managed bashrc's completion functions in a non-interactive bash, with
# the real bash-completion library and the real git completion, the way bash
# calls them: it sets COMP_WORDS, COMP_CWORD, COMP_LINE, and COMP_POINT and calls
# the function registered for the command.

BASH_COMPLETION = '/usr/share/bash-completion/bash_completion'.freeze
BASHRC = File.expand_path('../data/home/.config/archon/bashrc', __dir__)

unless File.exist?(BASH_COMPLETION)
  puts 'SKIP: bash-completion is not installed.'
  exit 0
end

def assert(condition, message = 'assertion failed')
  raise message unless condition
end

def assert_equal(expected, actual)
  assert expected == actual, "expected #{expected.inspect}, got #{actual.inspect}"
end

# Splits a line like bash does when `=` is a word break.
def split_words(line)
  words = line.scan(/[=:]|[^\s=:]+/)
  words << '' if line.empty? || line.match?(/\s\z/)
  words
end

# Only these variables reach the shell, so the user's completion files, such as
# those under ~/.local/share/bash-completion or beside a PATH directory, cannot
# affect a test.
def test_env(root, path_dirs = [])
  {
    'HOME' => root,
    'PATH' => (path_dirs + ['/usr/bin', '/bin']).join(':'),
    'XDG_DATA_HOME' => "#{root}/.local/share",
    'XDG_DATA_DIRS' => '/usr/share',
    'BASH_COMPLETION_USER_DIR' => "#{root}/.local/share/bash-completion",
    'BASH_COMPLETION_USER_FILE' => "#{root}/.bash_completion",
    'GIT_CONFIG_GLOBAL' => '/dev/null',
    'GIT_CONFIG_SYSTEM' => '/dev/null'
  }
end

# Returns the lines of COMPREPLY, plus "NOSPACE" when the function asked bash
# not to add a space, or "UNREGISTERED" when the command has no completion.
# A `|` in the line marks the cursor; without one, the cursor is at the end.
def complete(root, line, path_dirs: [], &setup)
  point = line.index('|') || line.length
  line = line.delete('|')
  words = split_words(line)
  cword = split_words(line[0...point]).length - 1
  script = <<~BASH
    source #{BASH_COMPLETION.shellescape}
    export XDG_CONFIG_HOME=#{File.dirname(BASHRC, 2).shellescape}
    #{setup&.call}
    source #{BASHRC.shellescape}
    nospace=
    compopt() { [[ "$*" == *nospace* ]] && nospace=1; return 0; }
    COMP_WORDS=(#{words.shelljoin})
    COMP_CWORD=#{cword}
    COMP_LINE=#{line.shellescape}
    COMP_POINT=#{point}
    spec=$(complete -p "${COMP_WORDS[0]##*/}" 2>/dev/null) || { echo UNREGISTERED; exit 0; }
    function_name=${spec#*-F }
    function_name=${function_name%% *}
    COMPREPLY=()
    "$function_name"
    printf '%s\\n' "${COMPREPLY[@]}"
    [[ -n $nospace ]] && echo NOSPACE
    exit 0
  BASH
  output, status = Open3.capture2e(test_env(root, path_dirs), 'bash', '--noprofile', '--norc', '-c', script,
                                   chdir: root, unsetenv_others: true)
  assert status.success?, output
  output.lines.map(&:chomp)
end

def write_executable(path, body)
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path, "#!/bin/bash\n#{body}\n")
  FileUtils.chmod(0o755, path)
end

MARKER = '# archon-completion: __complete'

# The fake program answers by the last word, so each case names its behavior.
FAKE_PROGRAM = <<~'BASH'.freeze
  # archon-completion: __complete
  [[ $1 == __complete ]] || { echo "unknown command: $1" >&2; exit 1; }
  shift
  echo "debug output that must not reach the terminal" >&2
  case "$*" in
    '') printf 'words\nbuild\nrun\n' ;;
    ru) printf 'words\nrun\n' ;;
    'run ') printf 'words\n--fast\n--slow\n' ;;
    'verify --kind=co') printf 'words\n--kind=code\n' ;;
    'verify --kind=') printf 'words\n--kind=code\n--kind=doc\n' ;;
    'verify --kind') printf 'words\n--kind=\n' ;;
    'check-start app --s') printf 'words\n--service\n' ;;
    'build trading-chart-c') printf 'words\ntrading-chart-core\n' ;;
    'at host:po') printf 'words\nhost:port\n' ;;
    alp) echo files ;;
    fail) printf 'words\nignored\n'; echo oops >&2; exit 1 ;;
    empty) ;;
    header) echo words ;;
  esac
BASH

def with_root
  Dir.mktmpdir('shell-completion-test') { |root| yield root }
end

def git(root, *args)
  _, status = Open3.capture2e(test_env(root), 'git', '-C', root, '-c', 'user.name=t', '-c', 'user.email=t@example.com',
                              *args, unsetenv_others: true)
  assert status.success?, "git #{args.join(' ')} failed"
end

TESTS = {
  'dev completes through ./bin/dev __complete' => lambda do |root|
    write_executable("#{root}/bin/dev", FAKE_PROGRAM)
    assert_equal %w[build run], complete(root, './bin/dev ')
    assert_equal %w[build run], complete(root, 'bin/dev ')
    assert_equal %w[build run], complete(root, "#{root}/bin/dev ")
  end,

  'dev never runs a command that is not bin/dev and completes file names' => lambda do |root|
    marker = "#{root}/ran"
    sentinel = "touch #{marker.shellescape}; printf 'words\\nSENTINEL\\n'"
    write_executable("#{root}/tool/dev", sentinel)
    write_executable("#{root}/pathdir/dev", sentinel)
    File.write("#{root}/alpha.txt", '')
    assert_equal ['alpha.txt'], complete(root, './tool/dev alp')
    assert_equal ['alpha.txt'], complete(root, 'dev alp', path_dirs: ["#{root}/pathdir"])
    assert !File.exist?(marker), 'a dev that is not bin/dev was run'
  end,

  'a bin/dev without the marker in its first 1024 bytes is never run' => lambda do |root|
    marker = "#{root}/ran"
    sentinel = "touch #{marker.shellescape}; printf 'words\\nSENTINEL\\n'"
    File.write("#{root}/alpha.txt", '')
    write_executable("#{root}/bin/dev", sentinel)
    assert_equal ['alpha.txt'], complete(root, './bin/dev alp')
    # write_executable adds a 12-byte shebang line; MARKER starts with "# ".
    # With 981 padding bytes the marker text ends at byte 1024, with 982 at 1025.
    write_executable("#{root}/bin/dev", "#{'#' * 982}#{MARKER}\n#{sentinel}")
    assert_equal ['alpha.txt'], complete(root, './bin/dev alp')
    write_executable("#{root}/bin/dev", "#{"\0" * 1100}\n#{MARKER}\n#{sentinel}")
    assert_equal ['alpha.txt'], complete(root, './bin/dev alp')
    write_executable("#{root}/bin/dev", "#{MARKER}\n#{sentinel}")
    FileUtils.chmod(0o311, "#{root}/bin/dev")
    assert_equal ['alpha.txt'], complete(root, './bin/dev alp')
    assert !File.exist?(marker), 'a bin/dev without the marker was run'
    write_executable("#{root}/bin/dev", "#{'#' * 981}#{MARKER}\n#{sentinel}")
    assert_equal ['SENTINEL'], complete(root, './bin/dev alp')
    assert File.exist?(marker), 'a bin/dev with the marker at the limit was not run'
    File.delete(marker)
    write_executable("#{root}/bin/dev", "#{MARKER}\n#{sentinel}")
    assert_equal ['SENTINEL'], complete(root, './bin/dev alp')
    assert File.exist?(marker), 'a bin/dev with the marker was not run'
  end,

  'a command word with a leading ~ is expanded' => lambda do |root|
    write_executable("#{root}/x/bin/dev", FAKE_PROGRAM)
    assert_equal %w[build run], complete(root, '~/x/bin/dev ')
  end,

  'the program gets the current word only up to the cursor' => lambda do |root|
    write_executable("#{root}/bin/dev", FAKE_PROGRAM)
    assert_equal ['run'], complete(root, './bin/dev ru|n')
    assert_equal ['run'], complete(root, './bin/dev ru|n --fast')
    assert_equal ['code'], complete(root, './bin/dev verify --kind=co|de')
  end,

  'dev falls back to file names when bin/dev is not an executable file' => lambda do |root|
    FileUtils.mkdir_p("#{root}/bin")
    File.write("#{root}/bin/dev", FAKE_PROGRAM)
    File.write("#{root}/alpha.txt", '')
    assert_equal ['alpha.txt'], complete(root, './bin/dev alp')
  end,

  'files asks for file name completion' => lambda do |root|
    write_executable("#{root}/bin/dev", FAKE_PROGRAM)
    File.write("#{root}/alpha.txt", '')
    assert_equal ['alpha.txt'], complete(root, './bin/dev alp')
  end,

  'a nonzero exit completes nothing' => lambda do |root|
    write_executable("#{root}/bin/dev", FAKE_PROGRAM)
    assert_equal [''], complete(root, './bin/dev fail')
  end,

  'empty output and a header without choices complete nothing' => lambda do |root|
    write_executable("#{root}/bin/dev", FAKE_PROGRAM)
    assert_equal [''], complete(root, './bin/dev empty')
    assert_equal [''], complete(root, './bin/dev header')
  end,

  'the program gets a word with = or : whole, and bash gets only the replaced part' => lambda do |root|
    write_executable("#{root}/bin/dev", FAKE_PROGRAM)
    assert_equal ['code'], complete(root, './bin/dev verify --kind=co')
    assert_equal %w[code doc], complete(root, './bin/dev verify --kind=')
    assert_equal ['port'], complete(root, './bin/dev at host:po')
  end,

  'the cases from the trading-app simulation work' => lambda do |root|
    write_executable("#{root}/bin/dev", FAKE_PROGRAM)
    assert_equal ['run'], complete(root, './bin/dev ru')
    assert_equal %w[--fast --slow], complete(root, './bin/dev run ')
    assert_equal ['--service'], complete(root, './bin/dev check-start app --s')
    assert_equal ['trading-chart-core'], complete(root, './bin/dev build trading-chart-c')
  end,

  'a single choice ending in = adds no space' => lambda do |root|
    write_executable("#{root}/bin/dev", FAKE_PROGRAM)
    assert_equal ['--kind=', 'NOSPACE'], complete(root, './bin/dev verify --kind')
    assert_equal %w[build run], complete(root, './bin/dev ')
  end,

  'the program standard error is discarded' => lambda do |root|
    write_executable("#{root}/bin/dev", FAKE_PROGRAM)
    assert !complete(root, './bin/dev ru').join.include?('debug output')
  end,

  'arc and archon run the command as typed and pass the words' => lambda do |root|
    write_executable("#{root}/pathdir/arc", FAKE_PROGRAM)
    write_executable("#{root}/pathdir/archon", FAKE_PROGRAM)
    assert_equal %w[build run], complete(root, 'arc ', path_dirs: ["#{root}/pathdir"])
    assert_equal ['run'], complete(root, 'archon ru', path_dirs: ["#{root}/pathdir"])
  end,

  'arc without __complete completes nothing and prints nothing else' => lambda do |root|
    write_executable("#{root}/pathdir/arc", 'echo "usage: arc <command>" >&2; echo "usage: arc <command>"; exit 1')
    assert_equal [''], complete(root, 'arc ', path_dirs: ["#{root}/pathdir"])
  end,

  'the real arc completes its commands, short forms, and option values' => lambda do |root|
    cli_bin = File.expand_path('../components/archon-cli/bin', __dir__)
    assert_equal %w[start stop], complete(root, 'arc w h st', path_dirs: [cli_bin]).sort
    assert_equal ['codex'], complete(root, 'archon workspaces tmux start --ai co', path_dirs: [cli_bin])
    assert_equal ['--dry-run'], complete(root, 'arc p prune --d', path_dirs: [cli_bin])
  end,

  'git aliases are registered when plain and skipped when complex' => lambda do |root|
    registered = %w[gco gstp gst gcb gcn!]
    skipped = %w[gpsup gfagl glod ll]
    registered.each { |name| assert_equal ['_archon_complete_git_alias'], complete_registration(root, name) }
    skipped.each { |name| assert_equal [], complete_registration(root, name) }
  end,

  'gco completes branches and gstp completes stash entries' => lambda do |root|
    git(root, 'init', '-q', '-b', 'main')
    File.write("#{root}/file", "one\n")
    git(root, 'add', 'file')
    git(root, 'commit', '-q', '-m', 'one')
    git(root, 'branch', 'feature-x')
    File.write("#{root}/file", "two\n")
    git(root, 'stash', 'push', '-q')
    # Git's completion marks each choice for the shell to finish itself, so the
    # choices end in a space and NOSPACE is set.
    assert_equal ['feature-x ', 'NOSPACE'], complete(root, 'gco fea')
    assert_equal ['stash@{0} ', 'NOSPACE'], complete(root, 'gstp ')
  end
}.freeze

# Names the completion function registered for an alias, if any.
def complete_registration(root, name)
  script = <<~BASH
    source #{BASH_COMPLETION.shellescape}
    export XDG_CONFIG_HOME=#{File.dirname(BASHRC, 2).shellescape}
    source #{BASHRC.shellescape}
    complete -p #{name.shellescape} 2>/dev/null | sed -n 's/.* -F \\([^ ]*\\) .*/\\1/p'
    exit 0
  BASH
  output, = Open3.capture2e(test_env(root), 'bash', '--noprofile', '--norc', '-c', script, unsetenv_others: true)
  output.lines.map(&:chomp)
end

failures = []
TESTS.each do |name, test|
  with_root { |root| test.call(root) }
  puts "ok - #{name}"
rescue StandardError => e
  failures << name
  puts "FAIL - #{name}: #{e.message}"
end

abort "#{failures.length} shell completion test(s) failed" unless failures.empty?
