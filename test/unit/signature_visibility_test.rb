# frozen_string_literal: true

require "test_helper"
require "bulldogger/exec"
require "bulldogger/flt"
require "bulldogger/frames"
require "bulldogger/preflight"
require "rbs"

class SignatureVisibilityTest < Minitest::Test
  def setup
    super
    loader = RBS::EnvironmentLoader.new
    %w[json fileutils digest open3 shellwords stringio].each { |name| loader.add(library: name, version: nil) }
    loader.add(path: Pathname(__dir__).join("../../sig"))
    @builder = RBS::DefinitionBuilder.new(env: RBS::Environment.from_loader(loader).resolve_type_names)
  end

  def test_singleton_helpers_and_entry_points_agree_with_ruby
    [
      Bulldogger::CodeState, Bulldogger::RerunCommand, Bulldogger::Probe::Comparator,
      Bulldogger::Probe::Writer, Bulldogger::ExecutionTarget, Bulldogger::Exec,
      Bulldogger::Flt, Bulldogger::Frames, Bulldogger::Preflight
    ].each do |mod|
      definition = @builder.build_singleton(RBS::TypeName.parse("::#{mod.name}"))
      singleton = mod.singleton_class
      instances = @builder.build_instance(RBS::TypeName.parse("::#{mod.name}"))
      mod.private_instance_methods(false).each do |name|
        refute instances.methods[name]&.public?, "#{mod}##{name}"
      end
      (singleton.public_instance_methods(false) + singleton.private_instance_methods(false)).each do |name|
        method = definition.methods[name]
        assert method, "#{mod}.#{name} is missing from the signatures"
        assert_equal singleton.public_method_defined?(name), method.public?, "#{mod}.#{name}"
      end
    end
  end

  def test_bucket_readers_are_internal
    bucket = Bulldogger::Probe::Bucket
    definition = @builder.build_instance(RBS::TypeName.parse("::#{bucket.name}"))
    %i[count classes nil_count samples].each do |name|
      assert bucket.protected_method_defined?(name)
      refute definition.methods[name]&.public?, "Bucket##{name}"
    end
    assert definition.methods[:merge!].public?
  end
end
