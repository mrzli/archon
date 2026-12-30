require_relative 'test_helpers'

def migrations_directory(fixture)
  File.join(fixture[:home], Archon::Shared::CHECKOUT, 'migrations')
end

# Each migration first appends its name to ~/ran, so tests see what ran and in which order.
def migration(fixture, name, body = '')
  write_executable(File.join(migrations_directory(fixture), name),
                   "#!/usr/bin/env bash\nset -euo pipefail\necho #{name} >> \"$HOME/ran\"\n#{body}\n")
end

def ran(fixture)
  path = File.join(fixture[:home], 'ran')
  File.exist?(path) ? File.readlines(path, chomp: true) : []
end

def record_path(fixture)
  File.join(fixture[:home], '.local/state/archon/migrations.json')
end

def recorded(fixture)
  JSON.parse(File.read(record_path(fixture))).map { |entry| entry['name'] }
end

FIRST = '2026-01-05-first.sh'
SECOND = '2026-02-01-second.sh'
THIRD = '2026-02-02-third.sh'

test('migrate runs waiting migrations once in name order, with the terminal it was given') do
  fixture do |fixture|
    migration(fixture, THIRD)
    migration(fixture, FIRST, 'read -r answer; echo "answered $answer"; echo "a warning" >&2')
    migration(fixture, SECOND)
    output, error, status = Open3.capture3(RbConfig.ruby, ARCHON, 'migrate', 'run', stdin_data: "yes\n")
    equal 0, status.exitstatus
    equal "Running #{FIRST}\nanswered yes\nRunning #{SECOND}\nRunning #{THIRD}\nRan 3 migrations.\n", output
    equal "a warning\n", error
    equal [FIRST, SECOND, THIRD], recorded(fixture)

    result = run_archon(%w[migrate run])
    equal [0, "No migrations are waiting.\n", ''], result.values_at(:status, :stdout, :stderr)
    equal [FIRST, SECOND, THIRD], ran(fixture)
  end
end

test('a failed migration stops the run, and the next run starts again with it') do
  fixture do |fixture|
    migration(fixture, FIRST)
    # Fails until ~/fixed exists, and shows what was recorded before it started.
    migration(fixture, SECOND, "cp \"#{record_path(fixture)}\" \"$HOME/record-before-second\"\n[[ -e $HOME/fixed ]] || exit 3")
    migration(fixture, THIRD)
    result = run_archon(%w[migrate run])
    equal 1, result[:status]
    equal "Migration failed: #{SECOND}: bash exited with status 3\n", result[:stderr]
    equal [FIRST, SECOND], ran(fixture)
    equal [FIRST], recorded(fixture)
    equal [FIRST], JSON.parse(File.read(File.join(fixture[:home], 'record-before-second'))).map { |entry| entry['name'] }

    File.write(File.join(fixture[:home], 'fixed'), '')
    equal 0, run_archon(%w[migrate run])[:status]
    equal [FIRST, SECOND, SECOND, THIRD], ran(fixture)
    equal [FIRST, SECOND, THIRD], recorded(fixture)
  end
end

test('status lists waiting and finished migrations with their times and runs nothing') do
  fixture do |fixture|
    home, state_home = fixture[:home], ENV['XDG_STATE_HOME']
    migration(fixture, FIRST)
    now = -> { Time.new(2026, 3, 4, 5, 6, 7, '+01:00') }
    status, = capture { Archon::Migrate.run_migrate(['run'], home: home, state_home: state_home, now: now) }
    equal 0, status
    equal [{ 'name' => FIRST, 'finished_at' => '2026-03-04T04:06:07Z' }], JSON.parse(File.read(record_path(fixture)))

    migration(fixture, SECOND)
    # A zone nine hours ahead of UTC.
    result = run_archon(%w[migrate status], { 'TZ' => 'JST-9' })
    equal 0, result[:status]
    equal "Waiting:\n  #{SECOND}\nFinished:\n  #{FIRST}  2026-03-04 13:06\n", result[:stdout]
    equal [FIRST], ran(fixture)
  end
end

test('status shows a time recorded with another offset in local time') do
  fixture do |fixture|
    migration(fixture, FIRST)
    FileUtils.mkdir_p(File.dirname(record_path(fixture)))
    File.write(record_path(fixture), JSON.generate([{ 'name' => FIRST, 'finished_at' => '2026-03-04T23:06:07-05:00' }]))
    status, output, = capture do
      Archon::Migrate.run_migrate(['status'], home: fixture[:home], state_home: ENV['XDG_STATE_HOME'],
                                              to_local: ->(time) { time.getlocal('+02:00') })
    end
    equal 0, status
    equal "No migrations are waiting.\nFinished:\n  #{FIRST}  2026-03-05 06:06\n", output
  end
end

test('a deleted migration keeps its record, which status leaves out') do
  fixture do |fixture|
    migration(fixture, FIRST)
    equal 0, run_archon(%w[migrate run])[:status]
    File.delete(File.join(migrations_directory(fixture), FIRST))
    equal "No migrations are waiting.\n", run_archon(%w[migrate status])[:stdout]
    migration(fixture, SECOND)
    equal 0, run_archon(%w[migrate run])[:status]
    equal [FIRST, SECOND], recorded(fixture)
    assert !run_archon(%w[migrate status])[:stdout].include?(FIRST)
  end
end

test('a missing folder, or one without scripts, has nothing waiting') do
  fixture do |fixture|
    [nil, '.gitkeep', 'notes.md'].each do |file|
      if file
        FileUtils.mkdir_p(migrations_directory(fixture))
        File.write(File.join(migrations_directory(fixture), file), '')
      end
      [%w[migrate run], %w[migrate status]].each do |arguments|
        result = run_archon(arguments)
        equal [0, "No migrations are waiting.\n", ''], result.values_at(:status, :stdout, :stderr)
      end
    end
    assert !File.exist?(record_path(fixture))
  end
end

['cleanup.sh', '2026-13-01-no-such-month.sh', '2026-01-01.sh'].each do |name|
  test("a script named #{name} is an error before anything runs") do
    fixture do |fixture|
      migration(fixture, FIRST)
      migration(fixture, name)
      [%w[migrate run], %w[migrate status]].each do |arguments|
        result = run_archon(arguments)
        equal 1, result[:status]
        assert result[:stderr].include?("#{File.join(migrations_directory(fixture), name)} needs a name such as YYYY-MM-DD-what-it-does.sh"),
               result[:stderr]
      end
      equal [], ran(fixture)
    end
  end
end

{
  'that is not JSON' => '[{',
  'that is empty' => '',
  'that is not a list' => '{}',
  'with an entry that lacks a time' => %([{"name": "#{FIRST}"}]),
  'with an invalid time' => %([{"name": "#{FIRST}", "finished_at": "yesterday"}])
}.each do |description, content|
  test("a record #{description} is an error and stays as it is") do
    fixture do |fixture|
      migration(fixture, FIRST)
      FileUtils.mkdir_p(File.dirname(record_path(fixture)))
      File.write(record_path(fixture), content)
      [%w[migrate run], %w[migrate status]].each do |arguments|
        result = run_archon(arguments)
        equal 1, result[:status]
        assert result[:stderr].include?("Unreadable migration record #{record_path(fixture)}"), result[:stderr]
      end
      equal [], ran(fixture)
      equal content, File.read(record_path(fixture))
    end
  end
end

test('a record that cannot be written keeps the earlier one') do
  fixture do |fixture|
    migration(fixture, FIRST)
    equal 0, run_archon(%w[migrate run])[:status]
    earlier = File.read(record_path(fixture))
    directory = File.dirname(record_path(fixture))
    migration(fixture, SECOND, "chmod 500 \"#{directory}\"")
    begin
      result = run_archon(%w[migrate run])
      equal 1, result[:status]
      assert result[:stderr].include?("Migration failed: #{SECOND} succeeded but could not be recorded"), result[:stderr]
      equal earlier, File.read(record_path(fixture))
      equal ['migrations.json'], Dir.children(directory)
    ensure
      File.chmod(0o700, directory)
    end
  end
end

test('the record is under XDG_STATE_HOME, or ~/.local/state without it') do
  fixture do |fixture|
    migration(fixture, FIRST)
    elsewhere = File.join(fixture[:root], 'state')
    equal 0, run_archon(%w[migrate run], 'XDG_STATE_HOME' => elsewhere)[:status]
    assert File.file?(File.join(elsewhere, 'archon/migrations.json'))
    equal 0, run_archon(%w[migrate run], 'XDG_STATE_HOME' => nil)[:status]
    equal [FIRST], recorded(fixture)
  end
end

test('Ctrl+C during a migration leaves it waiting and keeps the finished ones') do
  fixture do |fixture|
    migration(fixture, FIRST)
    migration(fixture, SECOND, 'touch "$HOME/started"; sleep 30')
    log = File.join(fixture[:root], 'log')
    # A test run in the background ignores SIGINT, which the command would inherit.
    pid = Process.spawn(RbConfig.ruby, '-e', 'trap("INT", "DEFAULT"); exec(*ARGV)', RbConfig.ruby, ARCHON, 'migrate', 'run',
                        pgroup: true, %i[out err] => log)
    status = nil
    begin
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 20
      until File.exist?(File.join(fixture[:home], 'started'))
        assert Process.clock_gettime(Process::CLOCK_MONOTONIC) < deadline, "the migration did not start: #{File.read(log)}"
        sleep 0.01
      end
      # Ctrl+C signals the whole foreground process group.
      Process.kill('INT', -pid)
      _, status = Process.wait2(pid)
    ensure
      unless status
        Process.kill('KILL', -pid)
        Process.wait(pid)
      end
    end
    equal 130, status.exitstatus
    equal "Running #{FIRST}\nRunning #{SECOND}\n", File.read(log)
    equal [FIRST], recorded(fixture)
    assert run_archon(%w[migrate status])[:stdout].include?("Waiting:\n  #{SECOND}\n")
  end
end

[%w[migrate unknown], %w[migrate run extra], %w[migrate status extra], %w[migrate help extra]].each do |arguments|
  test("usage error: #{arguments.join(' ')}") do
    fixture do |fixture|
      migration(fixture, FIRST)
      result = run_archon(arguments)
      equal 2, result[:status]
      assert !result[:stderr].empty?
      equal [], ran(fixture)
    end
  end
end

test('migrate help runs nothing') do
  fixture do |fixture|
    migration(fixture, FIRST)
    [%w[migrate --help], %w[migrate help], %w[migrate run --help], %w[migrate status -h], %w[migrate help run]].each do |arguments|
      result = run_archon(arguments)
      equal 0, result[:status]
      assert result[:stdout].start_with?('Usage: archon migrate'), result[:stdout]
    end
    equal [], ran(fixture)
  end
end

test('migrate without a subcommand shows its help and runs nothing') do
  fixture do |fixture|
    migration(fixture, FIRST)
    result = run_archon(['migrate'])
    equal 2, result[:status]
    assert result[:stderr].start_with?("Missing command.\n\nUsage: archon migrate <run|status>\n"), result[:stderr]
    equal [], ran(fixture)
  end
end
