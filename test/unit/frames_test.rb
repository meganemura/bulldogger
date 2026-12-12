# frozen_string_literal: true

require "test_helper"
require "stringio"
require "bulldogger/frames"

# seed_from is private_class_method + module_function, called only
# from Frames.append_envelope in production. Every acceptance run
# passes a real integer seed; this test reaches the one path those
# runs never do -- a --seed value that Integer() cannot parse.
class FramesTest < Minitest::Test
  def test_result_reports_the_exit_code_or_terminating_signal
    { "exit 7" => "fail (exit 7)", "Process.kill(:TERM, Process.pid)" => "error (exit #{Signal.list.fetch('TERM')})" }.each do |source, expected|
      output = StringIO.new
      Bulldogger::Frames.run([RbConfig.ruby, "-e", source], output_dir: Bulldogger.config.output_dir, stdout: output)
      assert_includes output.string, "bulldogger result: #{expected}"
    end
  end

  def test_seed_from_returns_nil_for_an_unparseable_seed_value
    assert_nil Bulldogger::Frames.send(:seed_from, ["ruby", "-Itest", "app_test.rb", "--seed", "not-a-number"])
  end
end
