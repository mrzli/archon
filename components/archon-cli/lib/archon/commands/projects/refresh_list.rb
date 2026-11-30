require_relative '../../shared/process'

module Archon
  module Projects
    extend self
    # The repository whose README lists every repository; its own refresh script regenerates, commits, and pushes it.
    LIST_REPOSITORY = 'mrzli/repos'

    def refresh_list(root)
      path = File.join(root, LIST_REPOSITORY)
      unless Shared.path_exists?(File.join(path, '.git'))
        warn "#{LIST_REPOSITORY} was not found at #{path}. Run archon projects sync first."
        return 1
      end
      result = Shared.run_process('npm', %w[run refresh], cwd: path, stdio: :inherit)
      error = if result[:error].is_a?(Errno::ENOENT)
                'npm was not found'
              elsif result[:error]
                "could not start npm: #{result[:error].message}"
              elsif result[:signal]
                "npm was terminated by signal #{result[:signal]}"
              elsif result[:status] != 0
                "npm exited with status #{result[:status] || 'unknown'}"
              end
      return 0 unless error
      warn "Could not refresh #{LIST_REPOSITORY}: #{error}"
      1
    end
  end
end
