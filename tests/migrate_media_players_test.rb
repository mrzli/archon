require 'fileutils'
require 'open3'
require 'tmpdir'

# Runs the media player migration against temporary HOME directories, never the
# real home, and checks the files it leaves behind.

MIGRATION = File.expand_path('../migrations/migrate-media-players-to-omarchy-4-6.sh', __dir__)

def assert(condition, message = 'assertion failed')
  raise message unless condition
end

def assert_equal(expected, actual)
  assert expected == actual, "expected #{expected.inspect}, got #{actual.inspect}"
end

def run_migration(home)
  output, status = Open3.capture2e({ 'HOME' => home, 'PATH' => '/usr/bin:/bin' }, '/bin/bash', MIGRATION)
  assert status.success?, "migration failed: #{output}"
end

MIMEAPPS_BEFORE = <<~INI.freeze
  # Set by hand
  [Default Applications]
  image/png=mpv.desktop;imv.desktop;
  image/jpeg=omaview.desktop;
  image/webp=xmpv.desktop;
  video/mp4=mpv.desktop;
  audio/mpeg=vlc.desktop;mpv.desktop;
  audio/flac=vlc.desktop;
  application/ogg=mpv.desktop;
  application/pdf=mpv.desktop;
  text/plain=mpv.desktop;
  x-scheme-handler/http=firefox.desktop;

  [Added Associations]
  image/gif=imv.desktop;
  video/webm=omaview.desktop;firefox.desktop;
INI

MIMEAPPS_AFTER = <<~INI.freeze
  # Set by hand
  [Default Applications]
  image/webp=xmpv.desktop;
  audio/flac=vlc.desktop;
  application/pdf=mpv.desktop;
  text/plain=mpv.desktop;
  x-scheme-handler/http=firefox.desktop;

  [Added Associations]
INI

def write_file(path, content)
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path, content)
end

Dir.mktmpdir('archon-media-migration-') do |root|
  # A missing mimeapps.list and missing mpv directories succeed.
  empty_home = File.join(root, 'empty')
  FileUtils.mkdir_p(empty_home)
  run_migration(empty_home)
  assert(!File.exist?(File.join(empty_home, '.config/mimeapps.list')), 'a missing file must stay missing')

  # Only the matching lines go; other lines and sections stay in order.
  home = File.join(root, 'home')
  mimeapps = File.join(home, '.config/mimeapps.list')
  write_file(mimeapps, MIMEAPPS_BEFORE)
  write_file(File.join(home, '.config/mpv/mpv.conf'), "profile=gpu-hq\n")
  write_file(File.join(home, '.cache/mpv/shaders/cache.bin'), 'cache')
  write_file(File.join(home, '.config/other/keep.conf'), 'keep')

  run_migration(home)
  assert_equal(MIMEAPPS_AFTER, File.read(mimeapps))
  assert(!File.exist?(File.join(home, '.config/mpv')), '~/.config/mpv must be removed')
  assert(!File.exist?(File.join(home, '.cache/mpv')), '~/.cache/mpv must be removed')
  assert_equal('keep', File.read(File.join(home, '.config/other/keep.conf')))

  # A second run changes nothing.
  run_migration(home)
  assert_equal(MIMEAPPS_AFTER, File.read(mimeapps))

  # A file that holds only media lines is removed, as on a new install.
  only_media_home = File.join(root, 'only-media')
  only_media = File.join(only_media_home, '.config/mimeapps.list')
  write_file(only_media, "image/png=mpv.desktop;\nvideo/mp4=imv.desktop;\n")
  run_migration(only_media_home)
  assert(!File.exist?(only_media), 'a file left with no content must be removed')

  # A file with no media lines is left byte for byte unchanged.
  unchanged_home = File.join(root, 'unchanged')
  unchanged = File.join(unchanged_home, '.config/mimeapps.list')
  write_file(unchanged, "[Default Applications]\ntext/plain=firefox.desktop\n")
  run_migration(unchanged_home)
  assert_equal("[Default Applications]\ntext/plain=firefox.desktop\n", File.read(unchanged))
end

puts 'Media player migration tests passed.'
