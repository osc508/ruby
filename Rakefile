# frozen_string_literal: true

require "minitest/test_task"

Minitest::TestTask.create do |task|
  task.warning = true
end

desc "Check the signatures, by running the tests against them"
task :rbs do
  sh "rbs", "-I", "sig", "validate"
  types = {
    "RUBYOPT" => "-rrbs/test/setup",
    "RBS_TEST_TARGET" => "OSC508::*",
    "RBS_TEST_OPT" => "-I sig",
    "RBS_TEST_LOGLEVEL" => "error"
  }
  sh types, RbConfig.ruby, "-Ilib", "-Itest", "-e", "Dir['./test/*_test.rb'].each { |file| require file }"
end

task default: %i[test rbs]
