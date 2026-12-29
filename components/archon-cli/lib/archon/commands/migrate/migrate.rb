require 'date'
require 'fileutils'
require 'json'
require 'tempfile'
require 'time'
require_relative '../../shared/command_line'
require_relative '../../shared/paths'
require_relative '../../shared/process'

module Archon
  # Runs the checkout's one-time migration scripts and records on this machine which have finished.
  module Migrate
    extend self

    # A migration's name starts with the date it was added, which sets the order.
    NAME_PATTERN = /\A(\d{4})-(\d{2})-(\d{2})-.+\.sh\z/

    COMMAND = {
      name: 'migrate', summary: 'Run the migrations this machine has not run yet',
      help: {
        usage: ['archon migrate', 'archon migrate status'],
        description: <<~TEXT.chomp
          Run each migration in ~/#{Shared::CHECKOUT}/migrations that this machine
          has not run yet, in the order of their names. Stop at the first that fails.
        TEXT
      },
      errors: { unknown: "Unknown migrate command: %<word>s\n\n%<help>s", arguments: "Unexpected argument: %<first>s\n\n%<help>s" },
      entry: ->(arguments, _) { Migrate.run_migrate(arguments) },
      run: ->(_, context) { Migrate.apply(**context) },
      commands: [
        { name: 'help', hidden: true, kind: :help, target: true },
        { name: 'status', summary: 'List waiting and finished migrations without running any',
          help_words: CommandLine::HELP_FLAGS,
          run: ->(_, context) { Migrate.show_status(**context.slice(:home, :state_home)) } }
      ]
    }.freeze

    def run_migrate(arguments, home: Dir.home, state_home: ENV['XDG_STATE_HOME'], run: Shared.method(:run_process),
                    now: Time.method(:now))
      CommandLine.run(COMMAND, arguments, { home: home, state_home: state_home, run: run, now: now })
    end

    # The names of the migrations this machine has not run, in the order they run.
    def waiting(home:, state_home:)
      not_recorded(migration_names(home), load_record(record_path(home, state_home)))
    end

    def apply(home:, state_home:, run:, now:)
      path = record_path(home, state_home)
      record = load_record(path)
      names = not_recorded(migration_names(home), record)
      if names.empty?
        puts 'No migrations are waiting.'
        return 0
      end
      names.each do |name|
        puts "Running #{name}"
        result = run.call('bash', [File.join(migrations_directory(home), name)], stdio: :inherit)
        failure = Shared.process_failure(result, 'bash')
        raise "#{name}: #{failure}" if failure
        record += [{ 'name' => name, 'finished_at' => now.call.iso8601 }]
        save_record(path, record)
      end
      puts "Ran #{names.length} #{names.length == 1 ? 'migration' : 'migrations'}."
      0
    rescue StandardError => error
      warn "Migration failed: #{error.message}"
      1
    end

    def show_status(home:, state_home:)
      names = migration_names(home)
      record = load_record(record_path(home, state_home))
      waiting = not_recorded(names, record)
      if waiting.empty?
        puts 'No migrations are waiting.'
      else
        puts 'Waiting:', waiting.map { |name| "  #{name}" }
      end
      times = record.to_h { |entry| [entry['name'], entry['finished_at']] }
      finished = names - waiting
      unless finished.empty?
        width = finished.map(&:length).max
        puts 'Finished:'
        finished.each do |name|
          puts "  #{name.ljust(width)}  #{Time.iso8601(times.fetch(name)).strftime('%Y-%m-%d %H:%M')}"
        end
      end
      0
    rescue StandardError => error
      warn "Migration status failed: #{error.message}"
      1
    end

    private

    def migrations_directory(home)
      File.join(home, Shared::CHECKOUT, 'migrations')
    end

    def record_path(home, state_home)
      File.join(Shared.state_directory(home: home, state_home: state_home), 'migrations.json')
    end

    def not_recorded(names, record)
      names - record.map { |entry| entry['name'] }
    end

    # The sorted script names. Git keeps no empty folder, so a missing one holds no migrations.
    def migration_names(home)
      directory = migrations_directory(home)
      names = Dir.children(directory).select do |name|
        name.end_with?('.sh') && !name.start_with?('.') && File.file?(File.join(directory, name))
      end
      names.sort.each do |name|
        next if dated_name?(name)
        raise "#{File.join(directory, name)} needs a name that starts with its date, such as 2026-12-29-#{name}"
      end
    rescue Errno::ENOENT
      []
    end

    def dated_name?(name)
      match = NAME_PATTERN.match(name)
      !match.nil? && Date.valid_date?(*match.captures.map(&:to_i))
    end

    def load_record(path)
      record = JSON.parse(File.read(path))
      raise 'expected a list of migration names and finish times' unless record.is_a?(Array) && record.all? { |entry| record_entry?(entry) }
      record
    rescue Errno::ENOENT
      []
    rescue StandardError => error
      raise "Unreadable migration record #{path}: #{Shared.single_line(error.message)}"
    end

    def record_entry?(entry)
      return false unless entry.is_a?(Hash) && entry['name'].is_a?(String) && entry['finished_at'].is_a?(String)
      !Time.iso8601(entry['finished_at']).nil?
    rescue ArgumentError
      false
    end

    # Writes beside the record and renames over it, so an interrupted write keeps the earlier record.
    def save_record(path, record)
      FileUtils.mkdir_p(File.dirname(path))
      Tempfile.create(['migrations', '.json'], File.dirname(path)) do |file|
        file.write("#{JSON.pretty_generate(record)}\n")
        file.fsync
        file.close
        File.rename(file.path, path)
      end
    end
  end
end
