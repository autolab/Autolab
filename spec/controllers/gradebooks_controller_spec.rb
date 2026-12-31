require "rails_helper"
require_relative "controllers_shared_context"

RSpec.describe GradebooksController, type: :controller do
  include_context "controllers shared context"

  let(:student_cud) { course.course_user_data.find_by(user: student_user) }
  let(:instructor_cud) { course.course_user_data.find_by(user: instructor_user) }
  let(:ca_cud) { course.course_user_data.find_by(user: course_assistant_user) }
  let(:base_params) { { course_name: course.name, course_user_datum_id: student_cud.id } }

  describe "GET show" do
    it "sends an instructor to the full gradebook" do
      sign_in instructor_user
      get :show, params: base_params
      expect(response).to redirect_to(action: :view)
    end

    it "sends a course assistant to their section gradebook" do
      ca_cud.update!(section: "A")
      sign_in course_assistant_user
      get :show, params: base_params
      expect(response).to redirect_to(action: :view, section: "A")
    end

    it "sends a student to their student gradebook" do
      sign_in student_user
      get :show, params: base_params
      expect(response).to redirect_to(action: :student)
    end
  end

  describe "GET view" do
    let(:matrix) { instance_double(GradeMatrix) }

    before { allow(GradeMatrix).to receive(:new).and_return(matrix) }

    it "gives instructors all display options" do
      sign_in instructor_user
      get :view, params: base_params
      expect(response).to be_successful
      expect(controller.instance_variable_get(:@options)).to eq(
        linkify_andrew_ids: true,
        render_excused_grade_type: true,
        render_zeroed_grade_type: true,
        show_actions: true
      )
    end

    it "allows a course assistant to view their own section" do
      ca_cud.update!(section: "B")
      sign_in course_assistant_user
      get :view, params: base_params.merge(section: "B")
      expect(response).to be_successful
      expect(controller.instance_variable_get(:@options)).to eq(
        linkify_andrew_ids: false,
        render_excused_grade_type: false,
        render_zeroed_grade_type: false,
        show_actions: false
      )
    end

    it "prevents a course assistant from viewing another section" do
      ca_cud.update!(section: "B")
      sign_in course_assistant_user
      get :view, params: base_params.merge(section: "A")
      expect(response).to redirect_to(course_path(course))
      expect(flash[:error]).to eq("You can't view other section gradebooks.")
    end
  end

  describe "GET student" do
    it "shows a student their own gradebook" do
      sign_in student_user
      get :student, params: base_params
      expect(response).to be_successful
      expect(controller.instance_variable_get(:@_cud)).to eq(student_cud)
      expect(controller.instance_variable_get(:@categories_sorted))
        .to eq(course.assessment_categories)
    end

    it "allows an instructor to view a student in the course" do
      sign_in instructor_user
      get :student, params: base_params.merge(id: student_cud.id)
      expect(response).to be_successful
      expect(controller.instance_variable_get(:@_cud)).to eq(student_cud)
    end

    it "handles an unknown course user datum" do
      sign_in instructor_user
      get :student, params: base_params.merge(id: 0)
      expect(response).to redirect_to(course_course_user_datum_gradebook_path)
      expect(flash[:error]).to eq("Can't find requested user course data.")
    end

    it "prevents a student from viewing another student's grades" do
      other_cud = course.course_user_data.where(instructor: false, course_assistant: false)
                        .where.not(id: student_cud.id).first
      sign_in student_user
      get :student, params: base_params.merge(id: other_cud.id)
      expect(response).to redirect_to(course_course_user_datum_gradebook_path)
      expect(flash[:error]).to eq("You can't view other students' gradebooks.")
    end
  end

  describe "POST invalidate" do
    it "invalidates the matrix and returns to the gradebook" do
      sign_in instructor_user
      allow(GradeMatrix).to receive(:invalidate)
      post :invalidate, params: base_params
      expect(GradeMatrix).to have_received(:invalidate).with(course)
      expect(response).to redirect_to(action: :show)
    end
  end

  describe "GET statistics" do
    it "calculates assessment, category, and course statistics" do
      matrix = instance_double(GradeMatrix)
      allow(GradeMatrix).to receive(:new).and_return(matrix)
      allow(matrix).to receive(:has_assessment?).and_return(true)
      allow(matrix).to receive(:cells_for_assessment)
        .and_return([{ "final_score" => 8.0 }, { "final_score" => 10.0 }])
      allow(matrix).to receive(:has_category?).and_return(true)
      allow(matrix).to receive(:averages_for_category).and_return([80.0, 100.0])
      allow(matrix).to receive(:course_averages).and_return([85.0, 95.0])
      sign_in instructor_user

      get :statistics, params: base_params

      expect(response).to be_successful
      expect(controller.instance_variable_get(:@course_stats)).to eq(
        assessment.name => {
          median: 9.0, min: 8.0, max: 10.0, mean: 9.0, stddev: 1.0
        },
        "#{assessment.category_name} Average" => {
          median: 90.0, min: 80.0, max: 100.0, mean: 90.0, stddev: 10.0
        },
        "Course Average" => {
          median: 90.0, min: 85.0, max: 95.0, mean: 90.0, stddev: 5.0
        }
      )
    end
  end

  describe "POST bulk_release" do
    it "releases every unreleased score" do
      scores = Score.joins(:problem).where(problems: { assessment_id: course.assessment_ids })
      scores.update(released: false)
      sign_in instructor_user
      post :bulk_release, params: base_params
      expect(scores.reload.where(released: false)).to be_empty
      expect(response).to redirect_to(course_course_user_datum_gradebook_path(course,
                                                                              instructor_cud))
    end
  end
end
