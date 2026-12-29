require 'fileutils'
require 'json'
require 'tempfile'

module Archon
  module Shared
    extend self

    # Writes beside the target and renames over it, so readers never see a partial
    # file and an interrupted write keeps the earlier one.
    def write_json(path, value)
      FileUtils.mkdir_p(File.dirname(path))
      Tempfile.create([File.basename(path, '.json'), '.json'], File.dirname(path)) do |file|
        file.write("#{JSON.pretty_generate(value)}\n")
        file.fsync
        file.close
        File.rename(file.path, path)
      end
    end
  end
end
