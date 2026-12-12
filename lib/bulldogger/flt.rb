# frozen_string_literal: true
# rbs_inline: enabled

require "fileutils"
require "json"
require_relative "code_state"
require_relative "collector_environment"
require_relative "execution_target"
require_relative "frames"

module Bulldogger
  module Flt
    SCHEMA_VERSION = 1
    #: (String fid, Array[String] command, ?index: String?, ?output_dir: String, ?stdout: IO, ?stderr: IO) -> (Process::Status | Integer)
    def run(fid, command, index: nil, output_dir: ENV.fetch("BULLDOGGER_OUTPUT_DIR", "tmp/bulldogger"), stdout: $stdout, stderr: $stderr)
      target = ExecutionTarget.parse(fid, "flt")
      raise ArgumentError, "flt requires a command after --" if command.empty?

      code_state = CodeState.capture(target.root)
      return 1 unless ExecutionTarget.acceptable?(target, index: index, code_state: code_state, verb: "flt", stderr: stderr, fid: fid)

      output_dir = File.expand_path(output_dir)
      FileUtils.mkdir_p(output_dir)
      base_path = File.join(output_dir, "flt")
      env = CollectorEnvironment.build("flt_collector.rb", "BULLDOGGER_FLT_OUT" => base_path, "BULLDOGGER_FLT_FID" => fid)
      pid = Process.spawn(env, *command)
      _waited_pid, status = Process.wait2(pid)
      path = "#{base_path}-#{pid}.jsonl"
      records = File.file?(path) ? File.readlines(path, chomp: true).map { |entry| JSON.parse(entry) } : [] #: Array[json]
      summary = records.reverse.find { |record| record["type"] == "target_summary" }
      envelope = {
        "type" => "envelope", "schema_version" => SCHEMA_VERSION,
        "code_state" => code_state, "command" => command, "exit_status" => status.exitstatus
      } #: json
      if summary
        envelope["observed_calls"] = summary["observed_calls"]
        envelope["target_index"] = summary["target_index"]
        envelope["traced"] = false
      end
      File.open(path, "a") { |file| file.puts JSON.generate(envelope) }
      stdout.puts "bulldogger flt: #{path}"
      stdout.puts "bulldogger note: #{never_traced_note(summary)}" if summary
      stdout.puts "bulldogger result: #{Frames.send(:outcome, status)} (exit #{status.exitstatus || status.termsig})"
      status
    end

    module_function :run

    # RBS self? always exports its singleton copy. The helpers are
    # private on both sides, so share their private signatures.
    # @rbs!
    #   extend Flt
    #   private

    # @rbs skip
    module_function

    #: (json summary) -> String
    def never_traced_note(summary)
      calls = summary.fetch("observed_calls")
      "target was never traced (method called #{calls} #{calls == 1 ? 'time' : 'times'} in the test window, target was call ##{summary.fetch('target_index')})"
    end
    private_class_method :never_traced_note

  end
end
