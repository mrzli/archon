require 'fileutils'
require 'open3'
require 'tmpdir'

# Runs the media player migration against temporary HOME directories, never the
# real home, and checks the files it leaves behind and the package database
# changes it asks for.

MIGRATION = File.expand_path('../migrations/migrate-media-players-to-omarchy-4-6.sh', __dir__)

def assert(condition, message = 'assertion failed')
  raise message unless condition
end

def assert_equal(expected, actual)
  assert expected == actual, "expected #{expected.inspect}, got #{actual.inspect}"
end

# A fake pacman and sudo come first on PATH, so the migration never reaches the
# real package manager. The state file holds two lines: mpv's install reason,
# "explicit" (installed by the user), "dependency", or "absent", and its
# "Required By" value. The fake pacman answers -Qe and -Qi from them, and logs
# each change to the database.
FAKE_PACMAN = <<~'BASH'.freeze
  #!/bin/bash
  dir=$(dirname -- "$0")
  install=$(sed -n 1p -- "$dir/state")
  required=$(sed -n 2p -- "$dir/state")
  case "$*" in
    '-Qe mpv') [[ $install == explicit ]] ;;
    '-Qi mpv')
      [[ $install == absent ]] && exit 1
      printf 'Name            : mpv\nRequired By     : %s\n' "$required"
      ;;
    '-D --asdeps mpv')
      printf 'asdeps\n' >> "$dir/calls"
      printf 'dependency\n%s\n' "$required" > "$dir/state"
      ;;
    *) printf 'unexpected pacman arguments: %s\n' "$*" >&2; exit 99 ;;
  esac
BASH

FAKE_SUDO = "#!/bin/bash\nexec \"$@\"\n".freeze

# Creates a home directory and a bin directory holding the fake commands, with
# mpv's install reason and Required By value as given.
def scenario(root, name, install, required = 'None')
  base = File.join(root, name)
  bin = File.join(base, 'bin')
  FileUtils.mkdir_p(bin)
  File.write(File.join(bin, 'state'), "#{install}\n#{required}\n")
  File.write(File.join(bin, 'pacman'), FAKE_PACMAN)
  File.write(File.join(bin, 'sudo'), FAKE_SUDO)
  File.chmod(0o755, File.join(bin, 'pacman'), File.join(bin, 'sudo'))
  [File.join(base, 'home'), bin]
end

def run_migration(home, bin)
  output, status = Open3.capture2e({ 'HOME' => home, 'PATH' => "#{bin}:/usr/bin:/bin" }, '/bin/bash', MIGRATION)
  assert status.success?, "migration failed: #{output}"
end

# The package database changes the fake pacman recorded, one per line.
def pacman_changes(bin)
  path = File.join(bin, 'calls')
  File.exist?(path) ? File.read(path) : ''
end

MIMEAPPS_BEFORE = <<~INI.freeze
  # Set by hand
  [Default Applications]
  image/png=mpv.desktop;imv.desktop;
  image/jpeg=omaview.desktop;
  image/webp=xmpv.desktop;
  video/mp4=mpv.desktop;vlc.desktop;
  audio/mpeg=vlc.desktop;mpv.desktop;
  audio/flac=vlc.desktop;
  image/bmp = mpv.desktop;
  video/ogg = vlc.desktop ; mpv.desktop ;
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
  video/mp4=vlc.desktop;
  audio/mpeg=vlc.desktop;
  audio/flac=vlc.desktop;
  video/ogg=vlc.desktop;
  application/pdf=mpv.desktop;
  text/plain=mpv.desktop;
  x-scheme-handler/http=firefox.desktop;

  [Added Associations]
  video/webm=firefox.desktop;
INI

def write_file(path, content)
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path, content)
end

Dir.mktmpdir('archon-media-migration-') do |root|
  # A missing mimeapps.list and missing mpv directories succeed, and mpv is
  # absent, so the package database is left alone.
  home, bin = scenario(root, 'empty', 'absent')
  run_migration(home, bin)
  assert(!File.exist?(File.join(home, '.config/mimeapps.list')), 'a missing file must stay missing')
  assert_equal('', pacman_changes(bin))

  # Matching handlers go, other handlers on mixed lines stay, and other lines
  # and sections stay in order, with hand-edited spaces around the parts of a
  # line matched. mpv is explicit and required by owe, so it becomes a dependency.
  home, bin = scenario(root, 'home', 'explicit', 'owe')
  mimeapps = File.join(home, '.config/mimeapps.list')
  write_file(mimeapps, MIMEAPPS_BEFORE)
  write_file(File.join(home, '.config/mpv/mpv.conf'), "profile=gpu-hq\n")
  write_file(File.join(home, '.cache/mpv/shaders/cache.bin'), 'cache')
  write_file(File.join(home, '.config/other/keep.conf'), 'keep')

  run_migration(home, bin)
  assert_equal(MIMEAPPS_AFTER, File.read(mimeapps))
  assert(!File.exist?(File.join(home, '.config/mpv')), '~/.config/mpv must be removed')
  assert(!File.exist?(File.join(home, '.cache/mpv')), '~/.cache/mpv must be removed')
  assert_equal('keep', File.read(File.join(home, '.config/other/keep.conf')))
  assert_equal("asdeps\n", pacman_changes(bin))

  # A second run changes neither the file nor the package database.
  run_migration(home, bin)
  assert_equal(MIMEAPPS_AFTER, File.read(mimeapps))
  assert_equal("asdeps\n", pacman_changes(bin))

  # mpv that nothing requires stays explicit, so it never becomes an orphan.
  home, bin = scenario(root, 'unrequired', 'explicit', 'None')
  run_migration(home, bin)
  assert_equal('', pacman_changes(bin))

  # A file that holds only media lines is removed, as on a new install.
  home, bin = scenario(root, 'only-media', 'absent')
  only_media = File.join(home, '.config/mimeapps.list')
  write_file(only_media, "image/png=mpv.desktop;\nvideo/mp4=imv.desktop;\n")
  run_migration(home, bin)
  assert(!File.exist?(only_media), 'a file left with no lines must be removed')

  # A file that keeps only section headers stays, because its sections are kept.
  home, bin = scenario(root, 'headers', 'absent')
  headers = File.join(home, '.config/mimeapps.list')
  write_file(headers, "[Default Applications]\nimage/png=mpv.desktop;\n")
  run_migration(home, bin)
  assert_equal("[Default Applications]\n", File.read(headers))

  # A file with no media handlers is not rewritten: its bytes and modification
  # time stay the same, even without a final newline.
  home, bin = scenario(root, 'unchanged', 'dependency', 'owe')
  unchanged = File.join(home, '.config/mimeapps.list')
  write_file(unchanged, "[Default Applications]\ntext/plain=firefox.desktop")
  old_time = Time.at(1_000_000_000)
  File.utime(old_time, old_time, unchanged)
  run_migration(home, bin)
  assert_equal("[Default Applications]\ntext/plain=firefox.desktop", File.read(unchanged))
  assert_equal(old_time.to_i, File.mtime(unchanged).to_i)
  assert_equal('', pacman_changes(bin))
end

puts 'Media player migration tests passed.'
