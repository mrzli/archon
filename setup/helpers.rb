require 'fileutils'

def log_step(message)
  puts "\n==> #{message}"
end

def log_info(message)
  puts "    #{message}"
end

def run(*command)
  system(*command, exception: true)
end

def capture(*command)
  output = IO.popen(command, &:read)
  raise "#{command.join(' ')} failed (#{$?.exitstatus})" unless $?.success?

  output
end

def command_available?(command)
  ENV.fetch('PATH').split(File::PATH_SEPARATOR).any? do |directory|
    path = File.join(directory, command)
    File.file?(path) && File.executable?(path)
  end
end

def package_installed?(package)
  system('pacman', '-Q', package, out: File::NULL, err: File::NULL)
end

# Installs a file outside the home directory, with its parent directories, unless the same file is already there.
# Returns whether it was already there.
def install_system_file(source, destination)
  installed = File.file?(destination) && FileUtils.identical?(source, destination)
  run 'sudo', 'install', '-D', '-m', '644', source, destination unless installed
  installed
end

def path_exists?(path)
  File.exist?(path) || File.symlink?(path)
end
