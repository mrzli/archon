require_relative 'command'
require_relative 'build'
require_relative '../git'

module Archon
  module Libraries
    def packages_root(home)
      File.expand_path('projects/personal/mrzli-jslib', home)
    end

    def empty_message(root)
      "No local Git repositories found in #{root}."
    end

    def local_repositories(root)
      # Repositories whose names start with a dot hold the owner's infrastructure, not packages.
      Projects.child_repositories(root).reject { |repository| repository.fetch(:name).start_with?('.') }
              .sort_by { |repository| repository.fetch(:name) }
    rescue Errno::ENOENT
      []
    end
  end
end
