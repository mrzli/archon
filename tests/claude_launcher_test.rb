require 'fileutils'
require 'open3'
require 'pty'
require 'tmpdir'

# Runs data/home/.local/bin/claude with a PATH that holds only fake programs, so
# it cannot start a real Claude Code session or a systemd scope.

SCRIPT = File.expand_path('../data/home/.local/bin/claude', __dir__)
ARGUMENTS = ['two words', '$HOME', "it's", ''].freeze
# A script that starts itself again never ends, so every run has a time limit.
# --foreground keeps the command in the pseudo-terminal's foreground.
TIME_LIMIT = %w[/usr/bin/timeout --foreground 10].freeze
SCOPE_ARGUMENTS = %w[--user --scope --quiet --collect --slice=app-graphical-claude.slice --expand-environment=no
                     -p MemoryMax=24G -p MemorySwapMax=2G -p OOMPolicy=continue --].freeze

# Each fake claude records which one ran and its arguments.
FAKE_CLAUDE = <<~'BASH'.freeze
  #!/bin/bash
  printf '%s\0' "$0" "$@" > "$FAKE_ROOT/claude-call"
  exit 3
BASH
FAKE_SYSTEMD_RUN = <<~'BASH'.freeze
  #!/bin/bash
  printf '%s\0' "$@" > "$FAKE_ROOT/systemd-run-call"
  while [[ $1 != -- ]]; do shift; done
  shift
  exec "$@"
BASH
FAKE_SYSTEMCTL = <<~'BASH'.freeze
  #!/bin/bash
  [[ "$*" == '--user --quiet is-active app.slice' ]] || exit 99
  if [[ -f $FAKE_ROOT/no-manager ]]; then
    echo 'Failed to connect to bus' >&2
    exit 1
  fi
BASH

def assert(condition, message = 'assertion failed')
  raise message unless condition
end

def assert_equal(expected, actual)
  assert expected == actual, "expected #{expected.inspect}, got #{actual.inspect}"
end

def executable(path, content)
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path, content)
  File.chmod(0o755, path)
  path
end

def real_claude(root)
  "#{root}/real/claude"
end

def launcher_dir(root)
  "#{root}/home/.local/bin"
end

def dispatcher_dir(home)
  "#{home}/.local/state/omarchy/agent-accounts/bin"
end

def default_path(root)
  [launcher_dir(root), "#{root}/real", "#{root}/tools"]
end

def environment(root, path)
  { 'FAKE_ROOT' => root, 'HOME' => "#{root}/home", 'PATH' => path.join(':') }
end

# Runs claude found through PATH, as a shell or Omarchy's dispatcher does.
def run_piped(root, path: default_path(root))
  Open3.capture3(environment(root, path), *TIME_LIMIT, 'claude', *ARGUMENTS)
end

# Runs a Bash command in a pseudo-terminal and returns its output and status.
def run_in_terminal(root, command = 'exec claude "$@"', path: default_path(root))
  output = +''
  status = nil
  PTY.spawn(environment(root, path), *TIME_LIMIT, '/bin/bash', '-c', command, 'bash', *ARGUMENTS) do |reader, _writer, pid|
    begin
      loop { output << reader.readpartial(4096) }
    rescue EOFError, Errno::EIO
      # The terminal closes when the command ends.
    end
    status = Process.wait2(pid).last
  end
  [output, status]
end

def call(root, name)
  file = "#{root}/#{name}-call"
  File.exist?(file) ? File.read(file).split("\0", -1)[0...-1] : nil
end

def assert_direct(root, claude = real_claude(root))
  assert_equal [claude, *ARGUMENTS], call(root, 'claude')
  assert_equal nil, call(root, 'systemd-run')
end

TESTS = {}

def test(name, &body)
  TESTS[name] = body
end

test 'starts a session with a terminal in a limited scope and passes the arguments unchanged' do |root|
  output, status = run_in_terminal(root)
  assert_equal 3, status.exitstatus
  assert_equal '', output
  assert_equal [*SCOPE_ARGUMENTS, real_claude(root), *ARGUMENTS], call(root, 'systemd-run')
  assert_equal [real_claude(root), *ARGUMENTS], call(root, 'claude')
end

test 'starts Claude Code directly without a terminal' do |root|
  output, errors, status = run_piped(root)
  assert_equal 3, status.exitstatus
  assert_equal ['', ''], [output, errors]
  assert_direct(root)
end

test 'starts Claude Code directly when only input or only output is a terminal' do |root|
  ['exec claude "$@" </dev/null', 'exec claude "$@" >/dev/null'].each do |command|
    FileUtils.rm_f("#{root}/claude-call")
    _, status = run_in_terminal(root, command)
    assert_equal 3, status.exitstatus
    assert_direct(root)
  end
end

test 'warns and starts without limits when the user manager cannot be reached' do |root|
  File.write("#{root}/no-manager", '')
  output, status = run_in_terminal(root)
  assert_equal 3, status.exitstatus
  assert_equal "claude: cannot reach the systemd user manager; starting without session limits\r\n", output
  assert_direct(root)
end

test 'reports a missing Claude Code like a shell' do |root|
  File.delete(real_claude(root))
  output, errors, status = run_piped(root)
  assert_equal 127, status.exitstatus
  assert_equal ['', "claude: command not found\n"], [output, errors]
end

test 'does not run itself through another spelling of its directory' do |root|
  FileUtils.mkdir_p("#{root}/home/.local/share")
  spelling = "#{root}/home/.local/share/../bin"
  [[spelling, launcher_dir(root)], [launcher_dir(root), spelling]].each do |spellings|
    _, errors, status = run_piped(root, path: [*spellings, "#{root}/real", "#{root}/tools"])
    assert_equal 3, status.exitstatus
    assert_equal '', errors
    assert_direct(root)
  end
end

test 'takes the next claude after itself in PATH' do |root|
  earlier = executable("#{root}/earlier/claude", FAKE_CLAUDE)
  _, _, status = run_piped(root, path: [launcher_dir(root), "#{root}/real", "#{root}/earlier", "#{root}/tools"])
  assert_equal 3, status.exitstatus
  assert_direct(root)

  # Run by its full path, because a shell would find the earlier one.
  by_full_path = [*TIME_LIMIT, "#{launcher_dir(root)}/claude", *ARGUMENTS]
  FileUtils.rm_f("#{root}/claude-call")
  _, _, status = Open3.capture3(environment(root, ["#{root}/earlier", *default_path(root)]), *by_full_path)
  assert_equal 3, status.exitstatus
  assert_direct(root)

  FileUtils.rm_f("#{root}/claude-call")
  _, _, status = Open3.capture3(environment(root, ["#{root}/earlier", "#{root}/tools"]), *by_full_path)
  assert_equal 3, status.exitstatus
  assert_direct(root, earlier)
end

test "skips Omarchy's account dispatcher, of this home or another" do |root|
  ["#{root}/home", "#{root}/other"].each do |home|
    dispatcher = dispatcher_dir(home)
    executable("#{dispatcher}/claude", FAKE_CLAUDE)
    _, _, status = run_piped(root, path: [launcher_dir(root), dispatcher, "#{root}/real", "#{root}/tools"])
    assert_equal 3, status.exitstatus
    assert_direct(root)
  end
end

failures = []
TESTS.each do |name, body|
  Dir.mktmpdir('claude-launcher-test-') do |root|
    executable("#{launcher_dir(root)}/claude", File.read(SCRIPT))
    executable(real_claude(root), FAKE_CLAUDE)
    executable("#{root}/tools/systemd-run", FAKE_SYSTEMD_RUN)
    executable("#{root}/tools/systemctl", FAKE_SYSTEMCTL)
    # The script's interpreter line finds Bash through PATH.
    File.symlink('/bin/bash', "#{root}/tools/bash")
    body.call(root)
  end
  puts "ok - #{name}"
rescue StandardError => e
  failures << name
  puts "FAIL - #{name}: #{e.message}"
end

abort "#{failures.length} Claude launcher test(s) failed" unless failures.empty?
