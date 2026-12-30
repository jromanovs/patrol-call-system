require "tempfile"
require "tmpdir"

# A Ruby script of the project run in a process of its own, forked from the
# one of the tests: it runs as it is written, with its own environment, folder
# and words, and does not start Ruby, and Rails, anew for every example. What
# only a start of its own shows (the file is executable, it asks for the
# libraries it uses) needs one example that starts it as a program.
module ScriptRuns
  Outcome = Data.define(:status, :printed, :message)

  # The programs that stand in for others, each made once for the run of the
  # tests and linked to where an example looks for it: macOS takes 50 ms to
  # look over a new program when it is first started.
  def stand_in(file, script)
    made = ScriptRuns.programs[script]
    FileUtils.mkdir_p(File.dirname(file))
    File.symlink(made, file)
  end

  def self.programs
    @programs ||= Hash.new do |made, script|
      made[script] = File.join(folder, made.size.to_s).tap { |file| File.write(file, "#!/bin/sh\n#{script}", perm: 0o755) }
    end
  end

  # What the scripts share, removed when the process of the tests ends.
  def self.folder
    @folder ||= Dir.mktmpdir.tap { |made| RSpec.configuration.after(:suite) { FileUtils.rm_rf(made) } }
  end

  def run_script(file, *words, env: {}, chdir: Rails.root)
    Tempfile.create("printed") do |printed|
      Tempfile.create("message") do |message|
        child = fork { ScriptRuns.become(file.to_s, words, env, chdir, printed, message) }
        _, ended = Process.wait2(child)
        Outcome.new(status: ended.exitstatus, printed: File.read(printed.path), message: File.read(message.path))
      end
    end
  end

  # exit! leaves out what the process of the tests has to do at its end; the
  # names the script gives stay apart from those of the libraries loaded here.
  def self.become(file, words, env, chdir, printed, message)
    STDOUT.reopen(printed)
    STDERR.reopen(message)
    [ STDOUT, STDERR ].each { |stream| stream.sync = true }
    ENV.update(env.transform_keys(&:to_s))
    ARGV.replace(words)
    Dir.chdir(chdir)
    exit!(ended { load(file, true) })
  end

  def self.ended
    yield
    0
  rescue SystemExit => finish
    finish.status
  rescue StandardError, ScriptError => error
    warn error.full_message
    1
  end
end

RSpec.configure do |config|
  config.include ScriptRuns
end
