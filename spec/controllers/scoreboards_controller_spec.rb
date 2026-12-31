require "rails_helper"
require_relative "controllers_shared_context"

RSpec.describe ScoreboardsController, type: :controller do
  render_views

  include_context "controllers shared context"

  let(:student_cud) { course.course_user_data.find_by(user: student_user) }
  let(:base_params) { { course_name: course.name, assessment_name: assessment.name } }

  describe "scoreboard management" do
    before { sign_in instructor_user }

    it "creates a scoreboard" do
      expect do
        post :create, params: base_params
      end.to change(Scoreboard, :count).by(1)
      expect(assessment.reload.scoreboard).to have_attributes(banner: "", colspec: "")
      expect(flash[:success]).to eq("Created scoreboard successfully.")
      expect(response).to redirect_to(edit_course_assessment_scoreboard_path(course, assessment))
    end

    it "reports a create validation failure" do
      allow_any_instance_of(Scoreboard).to receive(:save!)
        .and_raise(ActiveRecord::RecordInvalid.new(Scoreboard.new))
      post :create, params: base_params
      expect(flash[:error]).to start_with("Unable to create scoreboard:")
    end

    it "updates permitted scoreboard settings" do
      scoreboard = Scoreboard.create!(assessment:, banner: "old", colspec: "")
      patch :update, params: base_params.merge(scoreboard: {
                                                 banner: "new",
                                                 include_instructors: true,
                                                 assessment_id: 0
                                               })
      expect(scoreboard.reload).to have_attributes(banner: "new", include_instructors: true,
                                                   assessment_id: assessment.id)
      expect(flash[:success]).to eq("Scoreboard saved.")
    end

    it "reports invalid updates" do
      Scoreboard.create!(assessment:, banner: "old", colspec: "")
      patch :update, params: base_params.merge(scoreboard: { colspec: "not json" })
      expect(flash[:error]).to include("Colspec")
    end

    it "destroys a scoreboard" do
      Scoreboard.create!(assessment:, banner: "", colspec: "")
      expect do
        delete :destroy, params: base_params
      end.to change(Scoreboard, :count).by(-1)
      expect(flash[:success]).to eq("Scoreboard successfully deleted.")
      expect(response).to redirect_to(edit_course_assessment_path(course, assessment))
    end

    it "redirects when an assessment has no scoreboard" do
      get :edit, params: base_params
      expect(response).to redirect_to(course_assessment_path(course, assessment))
    end
  end

  describe "GET show" do
    before do
      Scoreboard.create!(assessment:, banner: "Fast submissions", colspec: "")
      sign_in student_user
    end

    it "builds and sorts entries from submission scores" do
      get :show, params: base_params
      expect(response).to be_successful
      expect(controller.instance_variable_get(:@grades)).to have_key(student_cud.id)
      expect(controller.instance_variable_get(:@sortedGrades).first[:entry].first).to eq("300.0")
      expect(response.body).to include("Fast submissions")
    end

    it "uses a valid custom column specification" do
      assessment.scoreboard.update!(colspec: '{"scoreboard":[{"hdr":"Runtime","asc":true}]}')
      student_cud.submissions.where(assessment:).update(autoresult: '{"scoreboard":[12.5]}')
      get :show, params: base_params
      expect(response).to be_successful
      expect(controller.instance_variable_get(:@colspec))
        .to eq([{ "hdr" => "Runtime", "asc" => true }])
      expect(controller.instance_variable_get(:@sortedGrades).first[:entry]).to eq([12.5])
    end
  end

  describe "scoreboard formatting and ordering" do
    let(:scoreboard) { Scoreboard.new(assessment:, colspec: "") }

    before do
      controller.instance_variable_set(:@assessment, assessment.reload)
      controller.instance_variable_set(:@scoreboard, scoreboard)
      controller.instance_variable_set(:@course, course)
      controller.instance_variable_set(:@cud,
                                       course.course_user_data.find_by(user: instructor_user))
    end

    it "summarizes blank, invalid, default, and custom column specs" do
      expect(controller.send(:emitColSpec, "")).to eq("Empty column specification")
      expect(controller.send(:emitColSpec, "{")).to eq("Invalid column spec")
      expect(controller.send(:emitColSpec, "null")).to include("TOTAL [desc]")
      expect(controller.send(:emitColSpec,
                             '{scoreboard:[{hdr:Speed,asc:true},{hdr:Score}]}'))
        .to eq("SPEED [asc] | SCORE [desc]")
    end

    it "creates the default entry from problem scores" do
      scores = assessment.reload.problems.index_with { |problem| problem.max_score / 2.0 }
                         .transform_keys(&:name)
      expect(controller.send(:createScoreboardEntry, scores, nil))
        .to eq(["150.0", 50.0, 50.0, 50.0])
    end

    it "extracts a custom entry from the autograder result" do
      scoreboard.colspec = '{"scoreboard":[{"hdr":"Runtime"}]}'
      result = controller.send(:createScoreboardEntry, {}, '{"scoreboard":[3.2]}')
      expect(result).to eq([3.2])
    end

    it "rejects a malformed custom autograder result" do
      scoreboard.colspec = '{"scoreboard":[{"hdr":"Runtime"}]}'
      expect do
        controller.send(:createScoreboardEntry, {}, '{"result":3.2}')
      end.to raise_error(StandardError)
      expect(flash.now[:error]).to include("scoreboard result is not an array")
    end

    it "orders default entries by total and then time" do
      high = { problems: { "p" => 2 }, time: 1.minute.ago }
      low = { problems: { "p" => 1 }, time: 2.minutes.ago }
      expect(controller.send(:scoreboardOrderSubmissions, high, low)).to eq(-1)

      tied_earlier = { problems: { "p" => 2 }, time: 3.minutes.ago }
      expect(controller.send(:scoreboardOrderSubmissions, tied_earlier, high)).to eq(-1)
    end

    it "honors ascending and descending custom columns" do
      allow(assessment).to receive(:has_autograder?).and_return(true)
      scoreboard.colspec = '{"scoreboard":[{"hdr":"Time","asc":true},{"hdr":"Score"}]}'
      a = { entry: [1, 5], time: 2.minutes.ago }
      b = { entry: [2, 10], time: 1.minute.ago }
      expect(controller.send(:scoreboardOrderSubmissions, a, b)).to eq(-1)

      a[:entry] = [2, 5]
      expect(controller.send(:scoreboardOrderSubmissions, a, b)).to eq(1)
    end
  end
end
