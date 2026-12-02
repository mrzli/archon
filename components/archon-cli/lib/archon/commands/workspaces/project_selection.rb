require 'fileutils'
require 'json'
require 'tempfile'
require_relative 'project_picker'
require_relative '../../shared/process'

module Archon
  module WorkspaceProjects
    extend self

    def discover_projects(home)
      cloned = File.join(home, 'projects/cloned')
      personal = File.join(home, 'projects/personal')
      owners = project_directories(personal)
      # The personal root is a project too, so one workspace can work across owners.
      root = real_directory?(personal) ? [personal] : []
      projects = project_directories(cloned) + root + owners +
                 owners.flat_map { |owner| project_directories(owner) }
      # Sorting by path components keeps each owner directly above its projects.
      projects.sort_by { |path| path.split(File::SEPARATOR) }
    end

    def project_directories(root)
      return [] unless real_directory?(root)
      Dir.children(root).map { |name| File.join(root, name) }
         .select { |path| real_directory?(path) }
         .select { |path| !File.basename(path).start_with?('.') || Shared.path_exists?(File.join(path, '.git')) }
    end

    def state_directory(home:, state_home:)
      File.join(state_home.to_s.empty? ? File.join(home, '.local/state') : state_home, 'archon')
    end

    def selection_path(backend, home:, state_home:)
      File.join(state_directory(home: home, state_home: state_home), 'workspaces', "#{backend}.json")
    end

    def load_selection(path, workspace: false)
      return workspace ? { 'workspace' => 1, 'projects' => [] } : { 'projects' => [] } unless File.exist?(path)
      selection = JSON.parse(File.read(path))
      unless selection.is_a?(Hash) && selection['projects'].is_a?(Array) &&
             selection['projects'].all? { |project| project.is_a?(String) } &&
             (!workspace || (selection['workspace'].is_a?(Integer) && (1..10).include?(selection['workspace'])))
        raise "Invalid saved selection: #{path}"
      end
      selection
    end

    def save_selection(path, selection)
      FileUtils.mkdir_p(File.dirname(path))
      Tempfile.create(['selection', '.json'], File.dirname(path)) do |file|
        file.write("#{JSON.pretty_generate(selection)}\n")
        file.close
        File.rename(file.path, path)
      end
    end

    private

    def real_directory?(path)
      File.directory?(path) && !File.symlink?(path)
    end
  end
end
