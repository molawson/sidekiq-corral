# frozen_string_literal: true

require "bundler/gem_tasks"
require "rake/testtask"

Rake::TestTask.new(:test) do |t|
  t.libs << "test"
  t.libs << "lib"
  t.test_files = FileList["test/**/test_*.rb"]
end

begin
  require "rubocop/rake_task"
  require "syntax_tree/rake_tasks"
rescue LoadError
  nil
else
  RuboCop::RakeTask.new
  SyntaxTree::Rake::CheckTask.new
  SyntaxTree::Rake::WriteTask.new
end

task default: %i[test]
