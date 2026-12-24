require 'fileutils'
require 'open3'
require 'rbconfig'
require 'tmpdir'

# Runs scripts/count-lines.rb against temporary repositories, with a global Git
# configuration of their own, so the user's settings cannot affect a test.

SCRIPT = File.expand_path('../scripts/count-lines.rb', __dir__)
EMAIL = 'me@example.com'.freeze
CLAUDE = 'Co-Authored-By: Claude <noreply@anthropic.com>'.freeze

def assert(condition, message = 'assertion failed')
  raise message unless condition
end

def assert_equal(expected, actual)
  assert expected == actual, "expected #{expected.inspect}, got #{actual.inspect}"
end

def env(root, zone: 'UTC')
  { 'HOME' => root, 'GIT_CONFIG_GLOBAL' => "#{root}/gitconfig", 'GIT_CONFIG_NOSYSTEM' => '1', 'TZ' => zone }
end

def git(root, repository, *arguments, extra_env: {})
  output, status = Open3.capture2e(env(root).merge(extra_env), 'git', '-C', "#{root}/#{repository}", *arguments)
  raise "git #{arguments.join(' ')} failed: #{output}" unless status.success?

  output
end

def init(root, repository)
  FileUtils.mkdir_p("#{root}/#{repository}")
  git(root, repository, 'init', '--quiet', '--initial-branch=main')
end

# Writes the files, where a nil content deletes one, and commits them.
def commit(root, repository, files, date: '2026-10-10 12:00:00 +0000', commit_date: date, message: 'Change',
           email: EMAIL)
  files.each do |path, content|
    full = "#{root}/#{repository}/#{path}"
    if content.nil?
      File.delete(full)
    else
      FileUtils.mkdir_p(File.dirname(full))
      File.binwrite(full, content)
    end
  end
  git(root, repository, 'add', '--all')
  git(root, repository, 'commit', '--quiet', '--allow-empty', '-m', message,
      extra_env: { 'GIT_AUTHOR_NAME' => 'Me', 'GIT_AUTHOR_EMAIL' => email, 'GIT_AUTHOR_DATE' => date,
                   'GIT_COMMITTER_NAME' => 'Me', 'GIT_COMMITTER_EMAIL' => email,
                   'GIT_COMMITTER_DATE' => commit_date })
end

def run_script(root, *arguments, zone: 'UTC')
  Open3.capture3(env(root, zone: zone), RbConfig.ruby, SCRIPT, *arguments)
end

# The CSV rows of the days with commits, as date => values by column name.
def daily(root, *arguments, zone: 'UTC')
  csv = "#{root}/daily.csv"
  _, errors, status = run_script(root, '--root', "#{root}/repos", '--csv', csv, *arguments, zone: zone)
  assert status.success?, errors
  header, *rows = File.readlines(csv, chomp: true).map { |line| line.split(',', -1) }
  rows.map { |row| header.zip(row).to_h }
      .reject { |row| row['commits'] == '0' }
      .to_h { |row| [row.delete('date'), row.transform_values(&:to_i)] }
end

def values(row, *names)
  row.values_at(*names)
end

TESTS = {}

def test(name, &block)
  TESTS[name] = block
end

test 'counts each kind of file, deletions and Claude co-authors' do |root|
  init(root, 'repos/app')
  commit(root, 'repos/app', {
           'lib/app.rb' => "alpha = 1\nbravo = 2\n", 'tests/app_test.rb' => "check_alpha\n",
           'src/view.test.ts' => "check_view\n", 'run-all' => "echo all\n", 'README.md' => "# App\ntext\n",
           'data.csv' => "1,2\n", 'vendor/lib.rb' => "vendored\n", 'yarn.lock' => "locked\n",
           '.scratch/probe.rb' => "probe\n", '.scratch/note.md' => "note\n"
         }, message: "Add\n\n#{CLAUDE}")
  commit(root, 'repos/app', { 'lib/app.rb' => "alpha = 1\n", 'data.csv' => nil }, date: '2026-10-11 12:00:00 +0000')

  rows = daily(root)
  names = %w[commits code_added tests_added deleted net docs_added claude_percent]
  assert_equal [1, 3, 2, 0, 5, 3, 100], values(rows.fetch('2026-10-10'), *names)
  assert_equal [1, 0, 0, 1, -1, 0, 0], values(rows.fetch('2026-10-11'), *names)
end

test 'a line is new once, in date order across repositories, and only when longer than 3 characters' do |root|
  init(root, 'repos/one')
  init(root, 'repos/two')
  commit(root, 'repos/two', { 'a.rb' => "shared line\n  end  \nvalue\n" }, date: '2026-10-10 12:00:00 +0000')
  commit(root, 'repos/one', { 'b.rb' => "    shared line\nother\nother\n" }, date: '2026-10-11 12:00:00 +0000')

  rows = daily(root)
  assert_equal [3, 2], values(rows.fetch('2026-10-10'), 'code_added', 'new')
  assert_equal [3, 1], values(rows.fetch('2026-10-11'), 'code_added', 'new')
end

test 'a moved file adds nothing' do |root|
  init(root, 'repos/app')
  commit(root, 'repos/app', { 'lib/app.rb' => "alpha\nbravo\n" })
  git(root, 'repos/app', 'config', 'diff.renames', 'false')
  commit(root, 'repos/app', { 'lib/app.rb' => nil, 'lib/moved/app.rb' => "alpha\nbravo\n" },
         date: '2026-10-11 12:00:00 +0000')

  assert_equal [1, 0, 0], values(daily(root).fetch('2026-10-11'), 'commits', 'code_added', 'deleted')
end

test 'lines that look like diff headers and invalid UTF-8 are counted' do |root|
  init(root, 'repos/app')
  commit(root, 'repos/app', { 'query.sql' => "-- old comment\nselect 1;\n" })
  commit(root, 'repos/app', { 'query.sql' => "++ plus line\n++ b/other.md\n\xFF\xFE broken\nselect 1;\n".b },
         date: '2026-10-11 12:00:00 +0000', message: "Fix \xC3 encoding".b)

  assert_equal [3, 1, 0], values(daily(root).fetch('2026-10-11'), 'code_added', 'deleted', 'docs_added')
end

test 'counts my commits by author date, without merges, each once' do |root|
  init(root, 'repos/app')
  commit(root, 'repos/app', { 'old.rb' => "before the start\n" },
         date: '2026-10-05 12:00:00 +0000', commit_date: '2026-10-20 12:00:00 +0000')
  commit(root, 'repos/app', { 'theirs.rb' => "someone else\n" }, email: 'other@example.com')
  git(root, 'repos/app', 'switch', '--quiet', '-c', 'side')
  commit(root, 'repos/app', { 'side.rb' => "side line\n" })
  git(root, 'repos/app', 'switch', '--quiet', 'main')
  commit(root, 'repos/app', { 'main.rb' => "main line\n" })
  git(root, 'repos/app', 'merge', '--quiet', '--no-ff', '-m', 'Merge', 'side',
      extra_env: { 'GIT_AUTHOR_NAME' => 'Me', 'GIT_AUTHOR_EMAIL' => EMAIL,
                   'GIT_COMMITTER_NAME' => 'Me', 'GIT_COMMITTER_EMAIL' => EMAIL })
  git(root, 'repos', 'clone', '--quiet', 'app', 'copy')
  git(root, 'repos/app', 'worktree', 'add', '--quiet', '-b', 'linked', "#{root}/repos/linked")
  init(root, 'repos/app-deps/node_modules/dependency')
  commit(root, 'repos/app-deps/node_modules/dependency', { 'dep.rb' => "dependency\n" })

  rows = daily(root)
  assert_equal ['2026-10-10'], rows.keys
  assert_equal [2, 2], values(rows['2026-10-10'], 'commits', 'code_added')
  output, = run_script(root, '--root', "#{root}/repos")
  assert output.include?('in 2 repositories'), output
end

test 'dates commits in local time' do |root|
  init(root, 'repos/app')
  commit(root, 'repos/app', { 'a.rb' => "alpha\n" }, date: '2026-10-10 23:30:00 +0000')

  assert_equal ['2026-10-11'], daily(root, zone: 'UTC-2').keys
end

test '--since limits the report while earlier lines still count as seen' do |root|
  init(root, 'repos/app')
  commit(root, 'repos/app', { 'a.rb' => "repeated line\n" })
  commit(root, 'repos/app', { 'b.rb' => "repeated line\nfresh line\n" }, date: '2026-10-12 12:00:00 +0000')

  rows = daily(root, '--since', '2026-10-11')
  assert_equal ['2026-10-12'], rows.keys
  assert_equal [2, 1], values(rows['2026-10-12'], 'code_added', 'new')
  assert File.readlines("#{root}/daily.csv")[1].start_with?('2026-10-11,0,0,0,0,0,0,0,'), 'no row for an empty day'
end

test 'prints months, repositories, the largest commits and every day' do |root|
  init(root, 'repos/group/app')
  commit(root, 'repos/group/app', { 'a.rb' => "line\n" * 1500 }, message: 'Add many lines')

  output, errors, status = run_script(root, '--root', "#{root}/repos")
  assert status.success?, errors
  assert output.match?(/^month +days +commits/), output
  # October 6 to 31 has 26 days.
  assert output.match?(/^2026-10 +26 +0\.0 +58 /), output
  assert output.match?(%r{^group/app +1 +1,500 }), output
  assert output.match?(%r{^group/app +2026-10-10 +1,500 +1  Add many lines$}), output
  assert output.match?(/^2026-10-06 +0 +0 /), output
end

test 'a repository without commits is not a failure' do |root|
  init(root, 'repos/empty')

  assert_equal({}, daily(root))
end

test 'a repository Git cannot read stops the script' do |root|
  init(root, 'repos/fine')
  commit(root, 'repos/fine', { 'a.rb' => "alpha\n" })
  # Inside another repository, which Git must not fall back to.
  FileUtils.mkdir_p("#{root}/repos/fine/broken/.git")

  output, errors, status = run_script(root, '--root', "#{root}/repos")
  assert !status.success?, output
  assert errors.include?("cannot read repository #{root}/repos/fine/broken"), errors
  assert_equal '', output
end

test 'a broken branch stops the script instead of lowering the totals' do |root|
  init(root, 'repos/app')
  commit(root, 'repos/app', { 'a.rb' => "alpha\n" })
  File.write("#{root}/repos/app/.git/refs/heads/damaged", "not a hash\n")

  output, errors, status = run_script(root, '--root', "#{root}/repos")
  assert !status.success?, output
  assert errors.include?("cannot read repository #{root}/repos/app"), errors
end

test 'rejects a date before the start and a missing root, and explains the options' do |root|
  _, errors, status = run_script(root, '--since', '2026-10-01')
  assert !status.success?
  assert errors.include?('--since must not be before 2026-10-06'), errors

  _, errors, status = run_script(root, '--root', "#{root}/missing")
  assert !status.success?
  assert errors.include?("#{root}/missing"), errors

  output, _, status = run_script(root, '--help')
  assert status.success?
  %w[--root --since --csv].each { |option| assert output.include?(option), output }
end

failures = []
TESTS.each do |name, body|
  Dir.mktmpdir('count-lines-test-') do |root|
    File.write("#{root}/gitconfig", "[user]\n\temail = #{EMAIL}\n")
    FileUtils.mkdir_p("#{root}/repos")
    body.call(root)
  end
  puts "ok - #{name}"
rescue StandardError => e
  failures << name
  puts "FAIL - #{name}: #{e.message}"
end

abort "#{failures.length} count-lines test(s) failed" unless failures.empty?
