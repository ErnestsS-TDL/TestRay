require "spec_helper"
require "tmpdir"

RSpec.describe "parallel runs" do
  describe "$AND_CLI_MAINROLE$ in ParallelRoles threads" do
    let(:runner) do
      CaseRunner.allocate.tap do |runner|
        def runner.single_action_exe(action, _role)
          action["seen"] = convert_value("$AND_CLI_MAINROLE$")
        end
      end
    end

    around do |example|
      previous = ENV["MAINROLE"]
      ENV["MAINROLE"] = "shared_role"
      example.run
    ensure
      ENV["MAINROLE"] = previous
      Thread.current[:testray_mainrole] = nil
    end

    it "is the case's own main role inside a ParallelCases thread" do
      action = {}
      Thread.new do
        Thread.current[:testray_parallel_case] = true
        Thread.current[:testray_mainrole] = "own_role"
        runner.start_parallel_actions({"role1" => [action]})
      end.join

      expect(action["seen"]).to eq("own_role")
    end

    it "is read from ENV outside ParallelCases" do
      action = {}
      Thread.current[:testray_mainrole] = "own_role"
      runner.start_parallel_actions({"role1" => [action]})

      expect(action["seen"]).to eq("shared_role")
    end

    it "is read from ENV when a role thread runs a FailCase with ParallelRoles" do
      action = {}
      Thread.new do
        Thread.current[:testray_mainrole] = "own_role"
        runner.start_parallel_actions({"role1" => [action]})
      end.join

      expect(action["seen"]).to eq("shared_role")
    end
  end

  describe "sync.txt cleanup" do
    around { |example| Dir.mktmpdir { |dir| Dir.chdir(dir) { example.run } } }

    # runs in a child process, as the cleanup happens at exit
    def write_sync_value_and_exit(overwritten_by: nil)
      pid = fork do
        $stdout.reopen(File::NULL)
        Object.new.extend(ControlFlowTypes).sync_steps_handler({"Value" => "mine"})
        File.write("sync.txt", overwritten_by) if overwritten_by
        exit(0)
      end
      Process.wait(pid)
    end

    before { skip "needs fork" unless Process.respond_to?(:fork) }

    it "deletes the file this process wrote" do
      write_sync_value_and_exit

      expect(File.exist?("sync.txt")).to eq(false)
    end

    it "keeps a value another process wrote later" do
      write_sync_value_and_exit(overwritten_by: "other")

      expect(File.read("sync.txt")).to eq("other")
    end
  end
end
