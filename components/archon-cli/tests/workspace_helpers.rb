require 'pty'
require 'timeout'
require_relative 'test_helpers'

# Every project fixture is a plain directory, with no Git metadata.
def workspace_directory(fixture, relative = 'personal/owner/project')
  path = File.join(fixture[:home], 'projects', relative)
  FileUtils.mkdir_p(path)
  path
end

def workspace_picker(paths)
  ->(*_, **_) { { 'projects' => paths } }
end

# Like a real terminal, the fixture keeps reading output, so a program that
# fills the terminal buffer, such as an attached Herdr client, never blocks on
# writing to it.
def workspace_terminal(arguments, executable: ARCHON, environment: {})
  PTY.open do |master, slave|
    slave.winsize = [14, 100]
    pid = Process.spawn(environment, RbConfig.ruby, executable, *arguments, in: slave, out: slave, err: slave)
    # Only the program holds the terminal, so the reader sees it end when the program exits.
    terminal_path = slave.path
    slave.close
    transcript = +''
    finished = false
    lock = Mutex.new
    output = ConditionVariable.new
    reader = Thread.new do
      loop do
        chunk = master.readpartial(16384)
        lock.synchronize do
          transcript << chunk
          output.broadcast
        end
      end
    rescue EOFError, Errno::EIO, IOError
      nil
    ensure
      lock.synchronize do
        finished = true
        output.broadcast
      end
    end
    snapshot = -> { lock.synchronize { transcript.dup } }
    wait = lambda do |text|
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 10
      lock.synchronize do
        until transcript.include?(text)
          remaining = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
          problem = finished ? 'terminal ended' : ('timed out' if remaining <= 0)
          raise "#{problem} before #{text.inspect}:\n#{transcript}" if problem
          output.wait(lock, remaining)
        end
      end
    end
    begin
      yield master, wait, snapshot
      _, status = Timeout.timeout(10) { Process.wait2(pid) }
      assert reader.join(10), 'terminal output did not end'
      echo = File.open(terminal_path, File::RDWR | File::NOCTTY, &:echo?)
      assert echo, 'terminal echo was not restored'
      [status.exitstatus, transcript]
    ensure
      begin
        Process.kill('KILL', pid)
        Process.wait(pid)
      rescue Errno::ESRCH, Errno::ECHILD
        nil
      end
      reader.kill
    end
  end
end

# A picker that records the pre-checked selection it was shown and answers with the given paths.
def recording_picker(answer, shown)
  lambda do |_, previous, **_|
    shown << previous.fetch('projects')
    answer.nil? ? nil : { 'projects' => answer }
  end
end

def no_confirmation
  ->(_) { raise 'must not ask for confirmation' }
end

# A picker that records the projects it listed, the missing ones and the pre-checked ones, and answers with the given paths.
def listing_picker(answer, shown)
  lambda do |projects, previous, missing:, **_|
    shown << { projects: projects, missing: missing, checked: previous.fetch('projects') }
    { 'projects' => answer }
  end
end
