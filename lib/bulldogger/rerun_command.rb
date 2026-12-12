# frozen_string_literal: true
# rbs_inline: enabled

require "shellwords"

module Bulldogger
  # Builds framework test selectors and complete shell rerun commands.
  # Replay execution and process management stay outside this module.
  module RerunCommand
    #: (test_info? test) -> String?
    def build(test)
      return nil unless test && test[:file] && test[:seed]

      arguments = case test[:framework]
                  when "minitest"
                    minitest_arguments(test)
                  when "rspec"
                    rspec_arguments(test)
                  end
      arguments && Shellwords.join(arguments)
    end

    #: (test_info test) -> String?
    def minitest_method(test)
      test[:id].to_s.split("#", 2)[1]
    end

    #: (test_info test) -> String?
    def rspec_location(test)
      "#{test[:file]}:#{test[:line]}" if test[:file] && test[:line]
    end

    module_function :build
    module_function :minitest_method
    module_function :rspec_location

    # RBS self? always exports its singleton copy. The helpers are
    # private on both sides, so share their private signatures.
    # @rbs!
    #   extend RerunCommand
    #   private

    # @rbs skip
    module_function

    #: (test_info test) -> Array[String]?
    def minitest_arguments(test)
      method_name = minitest_method(test)
      return nil unless method_name

      pattern = "/\\A#{Regexp.escape(method_name)}\\z/"
      ["bundle", "exec", "ruby", "-Itest", test[:file], "-n", pattern, "--seed", test[:seed].to_s]
    end
    private_class_method :minitest_arguments

    #: (test_info test) -> Array[String]?
    def rspec_arguments(test)
      location = rspec_location(test)
      return nil unless location

      ["bundle", "exec", "rspec", location, "--seed", test[:seed].to_s]
    end
    private_class_method :rspec_arguments
  end
end
