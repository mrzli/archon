require 'json'
require 'tempfile'
require_relative 'helpers'

def configure_codex
  log_step 'Configuring Codex'
  settings = {
    'model' => 'gpt-6.1-sol',
    'model_reasoning_effort' => 'high',
    'agents.enabled' => true,
    'agents.default_subagent_model' => 'gpt-6-luna',
    'agents.default_subagent_reasoning_effort' => 'high',
    'tui.status_line' => %w[model-with-reasoning current-dir git-branch thread-name context-used weekly-limit],
    'tui.keymap.chat.edit_queued_message' => 'alt-shift-up',
    'tui.keymap.chat.prompt_stack_back' => 'alt-shift-down'
  }
  # Codex's writer preserves unrelated TOML settings and comments. Its log is shown only on failure
  # because startup logs errors such as a revoked login, which writing settings does not need.
  Tempfile.create('archon-codex-log') do |log|
    IO.popen(['codex', 'app-server', '--stdio'], 'r+', err: log) do |server|
      requests = [
        ['initialize', { clientInfo: { name: 'archon', version: '1' } }],
        ['config/batchWrite', { edits: settings.map do |key_path, value|
          { keyPath: key_path, value: value, mergeStrategy: 'replace' }
        end }]
      ]
      requests.each_with_index do |(method, params), id|
        server.puts JSON.generate({ id: id, method: method, params: params })
        server.flush
        loop do
          response = JSON.parse(server.readline)
          next unless response['id'] == id
          raise response.fetch('error').fetch('message') if response['error']

          break
        end
        server.puts JSON.generate({ method: 'initialized' }) if id.zero?
      end
      server.close_write
    rescue EOFError, Errno::EPIPE
      # An exit shows up in whichever comes first, reading a reply or writing a request.
      raise 'Codex configuration writer exited before replying'
    end
  rescue StandardError
    log.rewind
    $stderr.write(log.read)
    raise
  end
  log_info 'Codex settings configured. Restart Codex to load them.'
end
