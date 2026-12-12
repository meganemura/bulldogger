# frozen_string_literal: true
# rbs_inline: enabled

require "fileutils"
require "json"
require_relative "code_state"
require_relative "collector_environment"

module Bulldogger
  # Runs one command with structural frame collection enabled.
  # It does not select tests or change command arguments.
  module Frames
    SCHEMA_VERSION = 1

    #: (Array[String] command, ?output_dir: String, ?stdout: IO | StringIO) -> Process::Status
    def run(command, output_dir: ENV.fetch("BULLDOGGER_OUTPUT_DIR", "tmp/bulldogger"), stdout: $stdout)
      raise ArgumentError, "frames requires a command after --" if command.empty?

      output_dir = File.expand_path(output_dir)
      FileUtils.mkdir_p(output_dir)
      base_path = File.join(output_dir, "frames")
      env = CollectorEnvironment.build("frames_collector.rb", "BULLDOGGER_FRAMES_OUT" => base_path)
      pid = Process.spawn(env, *command)
      _waited_pid, status = Process.wait2(pid)
      path = "#{base_path}-#{pid}.jsonl"
      append_envelope(path, command, status)
      stdout.puts "bulldogger frames: #{path}"
      stdout.puts result_line(status)
      status
    end

    module_function :run

    # RBS self? always exports its singleton copy. The helpers are
    # private on both sides, so share their private signatures.
    # @rbs!
    #   extend Frames
    #   private

    # @rbs skip
    module_function

    #: (String path, Array[String] command, Process::Status status) -> void
    def append_envelope(path, command, status)
      summary = read_summary(path)
      envelope = {
        "type" => "envelope",
        "schema_version" => SCHEMA_VERSION,
        "code_state" => CodeState.capture,
        "seed" => seed_from(command),
        "command" => command,
        "exit_status" => status.exitstatus,
        "outside_window_events" => summary.fetch("outside_window_events", 0)
      }
      File.open(path, "a") { |file| file.puts(JSON.generate(envelope)) }
    end
    private_class_method :append_envelope

    #: (String path) -> json
    def read_summary(path)
      return {} unless File.file?(path)

      File.foreach(path).filter_map do |line|
        record = JSON.parse(line)
        record if record["type"] == "summary"
      end.last || {}
    end
    private_class_method :read_summary

    #: (Array[String] command) -> Integer?
    def seed_from(command)
      index = command.index("--seed")
      return Integer(command[index + 1], 10) if index && command[index + 1]

      seed = command.find { |argument| argument.start_with?("--seed=") }
      seed && Integer(seed.delete_prefix("--seed="), 10)
    rescue ArgumentError
      nil
    end
    private_class_method :seed_from

    #: (Process::Status status) -> String
    def result_line(status)
      code = status.exitstatus || status.termsig || "unknown"
      "bulldogger result: #{outcome(status)} (exit #{code})"
    end
    private_class_method :result_line

    #: (Process::Status status) -> String
    def outcome(status)
      return "pass" if status.success?
      return "error" if status.signaled?

      "fail"
    end
    private_class_method :outcome
  end
end
