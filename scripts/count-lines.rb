#!/usr/bin/env ruby
# Reports how much code you committed per day, across your Git repositories.
# It only reads.

require 'date'
require 'etc'
require 'open3'
require 'optparse'

# Counting starts on the first day of using Claude.
START_DATE = Date.new(2026, 10, 6)
GIT_WORKERS = [Etc.nprocessors, 8].min
TOP_COMMITS = 15

CODE_EXTENSIONS = %w[
  cpp h hpp inc ts tsx js mjs cjs jsx py qml rb sh bash css html glsl vert frag
  cmake lua sql rs slint proto
].freeze
CODE_FILE_NAMES = %w[dev bashrc CMakeLists.txt].freeze
VENDORED_PATH = %r{(\A|/)(vendor|third_party|node_modules)/}
TEST_PATH = %r{
  (\A|/)(tests?|e2e|__tests__|[a-z_]+_tests)/ | \.(test|spec)\. | (\A|/)test_ |
  _test\. | Test\.(cpp|h|qml)\z | (\A|/)tst_
}x

Failure = Class.new(StandardError)
Repository = Data.define(:path, :name)
Commit = Data.define(:repository, :id, :time, :subject, :claude) do
  def date = time.to_date
end
# line_hashes stands for the added code and test lines that can count as new.
Changes = Data.define(:code, :tests, :deleted, :docs, :line_hashes)
Entry = Data.define(:commit, :changes, :new_lines) do
  def added = changes.code + changes.tests
end

Totals = Data.define(:commits, :claude_commits, :code, :tests, :deleted, :new_lines, :docs) do
  def self.of(entries)
    new(commits: entries.size,
        claude_commits: entries.count { |entry| entry.commit.claude },
        code: entries.sum { |entry| entry.changes.code },
        tests: entries.sum { |entry| entry.changes.tests },
        deleted: entries.sum { |entry| entry.changes.deleted },
        new_lines: entries.sum(&:new_lines),
        docs: entries.sum { |entry| entry.changes.docs })
  end

  def added = code + tests
  def net = added - deleted
  def claude_percent = commits.zero? ? nil : (100.0 * claude_commits / commits).round
end

def kind(path)
  name = File.basename(path)
  extension = name.include?('.') ? name[(name.rindex('.') + 1)..].downcase : ''
  return :ignored if path.match?(VENDORED_PATH) || extension == 'lock' || ['package-lock.json', 'LICENSE'].include?(name)
  return :ignored if path.start_with?('.scratch/') && extension != 'md'
  return :docs if extension == 'md'
  unless CODE_EXTENSIONS.include?(extension) || name.start_with?('run') || CODE_FILE_NAMES.include?(name)
    return :ignored
  end

  path.match?(TEST_PATH) ? :tests : :code
end

# Directories with a .git directory below root, root included. Linked worktrees
# and submodules have a .git file, so they are not listed. An unreadable
# directory raises, because it could hide a repository. One that vanishes during
# the search is skipped, as it hides none.
def find_repositories(root)
  repositories = []
  pending = [root]
  until pending.empty?
    directory = pending.pop
    begin
      children = Dir.children(directory)
    rescue Errno::ENOENT
      raise if directory == root

      next
    end
    children.each do |child|
      path = File.join(directory, child)
      begin
        next if child == 'node_modules' || !File.lstat(path).directory?
      rescue Errno::ENOENT
        next
      end

      if child == '.git'
        name = directory == root ? File.basename(root) : directory.delete_prefix(File.join(root, ''))
        repositories << Repository.new(path: directory, name: name)
      else
        pending << path
      end
    end
  end
  repositories.sort_by(&:path)
end

# Runs Git in a repository and yields its output as binary lines. Naming the Git
# directory keeps Git from falling back to an enclosing repository.
def git_lines(repository, arguments, input: '')
  command = ['git', "--git-dir=#{File.join(repository.path, '.git')}", '-c', 'core.quotepath=false', *arguments]
  # The C locale keeps Git's messages in English for the check below.
  Open3.popen3({ 'LC_ALL' => 'C' }, *command) do |stdin, stdout, stderr, process|
    writer = Thread.new do
      stdin.write(input)
    rescue Errno::EPIPE
      # Git stopped early; its status and message say why.
    ensure
      stdin.close
    end
    errors = Thread.new { stderr.read }
    stdout.binmode
    result = yield stdout.each_line
    writer.join
    message = errors.value.scrub.strip
    # Git skips a broken ref with only a warning, which would lower the totals.
    unless process.value.success? && !message.include?('broken')
      raise Failure, "cannot read repository #{repository.path}: #{message}"
    end

    result
  end
end

# Non-merge commits by the author on any local or remote-tracking branch.
def list_commits(repository, email)
  format = '%H%x00%at%x00%ae%x00%s%x00%(trailers:key=Co-Authored-By,valueonly,separator=%x2C)'
  arguments = ['log', '--branches', '--remotes', '--no-merges', '--no-show-signature', '-z', "--format=#{format}"]
  output = git_lines(repository, arguments) { |lines| lines.to_a.join }
  output.force_encoding(Encoding::UTF_8).scrub.split("\0", -1).each_slice(5).filter_map do |fields|
    next if fields.size < 5

    id, timestamp, author, subject, co_authors = fields
    next unless author == email

    commit = Commit.new(repository: repository, id: id, time: Time.at(Integer(timestamp)), subject: subject,
                        claude: co_authors.include?('Claude'))
    commit if commit.date >= START_DATE
  end
end

# The path in a "--- a/path" or "+++ b/path" diff header, nil for /dev/null.
def header_path(line)
  path = line.byteslice(4..).force_encoding(Encoding::UTF_8).scrub.chomp.chomp("\t")
  return nil if path == '/dev/null'

  path = path[1...-1] if path.start_with?('"')
  path.byteslice(2..)
end

def parse_changes(lines)
  changes = {}
  id = counts = old_kind = new_kind = nil
  in_header = false
  finish = -> { changes[id] = Changes.new(**counts) if id }
  lines.each do |line|
    if line.start_with?("\x01")
      finish.call
      id = line.byteslice(1..).chomp
      counts = { code: 0, tests: 0, deleted: 0, docs: 0, line_hashes: [] }
      in_header = false
    elsif line.start_with?('diff --git ')
      in_header = true
      old_kind = new_kind = nil
    elsif in_header
      # Only here are these headers: in a hunk, "--- " is a deleted line.
      if line.start_with?('--- ')
        path = header_path(line)
        old_kind = path && kind(path)
      elsif line.start_with?('+++ ')
        path = header_path(line)
        new_kind = path && kind(path)
      elsif line.start_with?('@@')
        in_header = false
      end
    elsif line.start_with?('+')
      case new_kind
      when :code, :tests
        counts[new_kind] += 1
        text = line.byteslice(1..).force_encoding(Encoding::UTF_8).scrub.strip
        counts[:line_hashes] << text.hash if text.length > 3
      when :docs
        counts[:docs] += 1
      end
    elsif line.start_with?('-')
      counts[:deleted] += 1 if old_kind == :code || old_kind == :tests
    end
  end
  finish.call
  changes
end

def read_changes(repository, commits)
  arguments = ['log', '--no-walk=unsorted', '--stdin', '--format=%x01%H', '--patch', '--unified=0', '--root',
               '--find-renames', '-l0', '--no-color', '--no-ext-diff', '--no-textconv', '--no-show-signature',
               '--submodule=short', '--src-prefix=a/', '--dst-prefix=b/']
  git_lines(repository, arguments, input: commits.map { |commit| "#{commit.id}\n" }.join) do |lines|
    parse_changes(lines)
  end
end

# Maps the items concurrently, keeping their order.
def in_parallel(items, workers)
  queue = Thread::Queue.new(items.each_with_index.to_a)
  queue.close
  results = Array.new(items.size)
  Array.new(workers) do
    Thread.new do
      Thread.current.report_on_exception = false
      while (item, index = queue.pop)
        results[index] = yield item
      end
    end
  end.each(&:join)
  results
end

# Every counted commit, in date order. A commit in several repositories counts
# once, in the first of them.
def read_entries(repositories, email)
  commits = in_parallel(repositories, GIT_WORKERS) { |repository| list_commits(repository, email) }
            .flatten.uniq(&:id)
  by_repository = commits.group_by(&:repository).to_a
  changes = in_parallel(by_repository, GIT_WORKERS) { |repository, own| read_changes(repository, own) }
            .reduce({}, :merge)

  seen = {}
  commits.sort_by { |commit| [commit.time, commit.id] }.map do |commit|
    own = changes.fetch(commit.id)
    new_lines = own.line_hashes.count do |line|
      first = !seen.key?(line)
      seen[line] = true
      first
    end
    Entry.new(commit: commit, changes: own, new_lines: new_lines)
  end
end

def number(value)
  value.to_s.reverse.scan(/\d{1,3}/).join(',').reverse.then { |text| value.negative? ? "-#{text}" : text }
end

# Aligns the columns: those in text_columns to the left, the numbers to the right.
def table(headers, rows, text_columns:)
  widths = headers.each_index.map { |column| [headers, *rows].map { |row| row[column].length }.max }
  [headers, *rows].map do |row|
    row.each_with_index.map do |cell, column|
      text_columns.include?(column) ? cell.ljust(widths[column]) : cell.rjust(widths[column])
    end.join('  ').rstrip
  end.join("\n")
end

TOTAL_HEADERS = ['commits', 'code', 'tests', 'deleted', 'net', 'new', 'docs', 'claude'].freeze

def total_cells(totals)
  [totals.commits, totals.code, totals.tests, totals.deleted, totals.net, totals.new_lines, totals.docs]
    .map { |value| number(value) } << (totals.claude_percent ? "#{totals.claude_percent}%" : '-')
end

def average_cells(totals, days)
  [format('%.1f', totals.commits.fdiv(days))] +
    [totals.code, totals.tests, totals.deleted, totals.net, totals.new_lines, totals.docs]
    .map { |value| number(value.fdiv(days).round) }
end

def month_tables(entries, days)
  by_month = entries.group_by { |entry| entry.commit.date.strftime('%Y-%m') }
  periods = days.group_by { |day| day.strftime('%Y-%m') }
                .map { |month, month_days| [month, month_days.size, Totals.of(by_month.fetch(month, []))] }
  periods << ['all', days.size, Totals.of(entries)]
  [
    'Totals per month',
    table(['month', 'days', *TOTAL_HEADERS],
          periods.map { |name, count, totals| [name, count.to_s, *total_cells(totals)] }, text_columns: [0]),
    '',
    'Averages per calendar day',
    table(['month', 'days', *TOTAL_HEADERS[0...-1]],
          periods.map { |name, count, totals| [name, count.to_s, *average_cells(totals, count)] }, text_columns: [0])
  ]
end

def repository_table(entries)
  rows = entries.group_by { |entry| entry.commit.repository }
                .map { |repository, own| [repository.name, Totals.of(own)] }
                .sort_by { |name, totals| [-totals.added, name] }
  ['Totals per repository',
   table(['repository', *TOTAL_HEADERS], rows.map { |name, totals| [name, *total_cells(totals)] },
         text_columns: [0])]
end

def top_commit_table(entries)
  top = entries.sort_by { |entry| [-entry.added, entry.commit.time] }.first(TOP_COMMITS)
  rows = top.map do |entry|
    commit = entry.commit
    [commit.repository.name, commit.date.iso8601, number(entry.added), number(entry.new_lines), commit.subject]
  end
  ["Commits that added the most code and tests (top #{TOP_COMMITS})",
   table(['repository', 'date', 'lines', 'new', 'subject'], rows, text_columns: [0, 1, 4])]
end

def daily_totals(entries, days)
  by_day = entries.group_by { |entry| entry.commit.date }
  days.map { |day| [day, Totals.of(by_day.fetch(day, []))] }
end

def daily_table(daily)
  ['Per day',
   table(['date', *TOTAL_HEADERS], daily.map { |day, totals| [day.iso8601, *total_cells(totals)] },
         text_columns: [0])]
end

def daily_csv(daily)
  header = 'date,commits,code_added,tests_added,deleted,net,new,docs_added,claude_percent'
  rows = daily.map do |day, totals|
    [day.iso8601, totals.commits, totals.code, totals.tests, totals.deleted, totals.net, totals.new_lines,
     totals.docs, totals.claude_percent].join(',')
  end
  [header, *rows].map { |line| "#{line}\n" }.join
end

def parse_options(arguments, default_root:)
  roots = []
  since = START_DATE
  csv = nil
  parser = OptionParser.new do |options|
    options.banner = <<~TEXT
      Usage: count-lines.rb [options]

      Reports the code you committed per day in the Git repositories under
      #{default_root}: non-merge commits on local and remote-tracking branches
      since #{START_DATE}, by the email in your global Git configuration, dated by
      author date. Lines are code, tests, or docs; other files are ignored. A line
      is "new" when its text, without surrounding space, is longer than 3
      characters and appeared in no earlier code or test line since #{START_DATE}.

    TEXT
    options.on('--root DIR', 'Search DIR instead of the default; may repeat') { |value| roots << value }
    options.on('--since DATE', "Report from DATE (YYYY-MM-DD, not before #{START_DATE})") do |value|
      raise Failure, "--since needs a date as YYYY-MM-DD, not #{value}" unless value.match?(/\A\d{4}-\d\d-\d\d\z/)

      since = Date.iso8601(value)
    rescue Date::Error
      raise Failure, "--since is not a date: #{value}"
    end
    options.on('--csv FILE', 'Also write the daily rows to FILE') { |value| csv = value }
    options.on('--help', 'Show this help') do
      puts options
      exit
    end
  end
  rest = parser.parse(arguments)
  raise Failure, "unexpected argument: #{rest.first}" unless rest.empty?
  raise Failure, "--since must not be before #{START_DATE}" if since < START_DATE

  roots = [default_root] if roots.empty?
  { roots: roots.map { |root| File.expand_path(root) }, since: since, csv: csv }
end

def global_email
  output, status = Open3.capture2('git', 'config', '--global', '--includes', 'user.email')
  raise Failure, 'the global Git configuration has no user.email' unless status.success?

  output.chomp
end

def report(shown, days, repository_count:, email:, today:)
  [
    "Commits by #{email} from #{days.first} to #{days.last} in #{repository_count} repositories.",
    "Today, #{today}, is not over.",
    '',
    *month_tables(shown, days),
    '',
    *repository_table(shown),
    '',
    *top_commit_table(shown),
    '',
    *daily_table(daily_totals(shown, days))
  ].join("\n")
end

def main(arguments)
  today = Date.today
  options = parse_options(arguments, default_root: File.join(Dir.home, 'projects'))
  raise Failure, "--since must not be after today, #{today}" if options[:since] > today

  email = global_email
  repositories = options[:roots].flat_map { |root| find_repositories(root) }.uniq(&:path)
  entries = read_entries(repositories, email)
  last_day = [today, *entries.map { |entry| entry.commit.date }].max
  days = (options[:since]..last_day).to_a
  shown = entries.select { |entry| entry.commit.date >= days.first }

  puts report(shown, days, repository_count: repositories.size, email: email, today: today)
  File.write(options[:csv], daily_csv(daily_totals(shown, days))) if options[:csv]
rescue Failure, OptionParser::ParseError, SystemCallError => error
  warn "count-lines: #{error.message}"
  exit 1
end

main(ARGV)
