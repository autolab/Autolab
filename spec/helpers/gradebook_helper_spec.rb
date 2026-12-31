require "rails_helper"

RSpec.describe GradebookHelper, type: :helper do
  let(:assessment) do
    instance_double(Assessment, id: 7, name: "lab", display_name: "Lab", category_name: "Labs")
  end
  let(:assessments) { double(ordered: [assessment]) }
  let(:user) do
    instance_double(User, email: "<student@example.com>", first_name: "<First>", last_name: "Last")
  end
  let(:cud) do
    instance_double(CourseUserDatum, id: 11, user:, course_number: "15213", lecture: "A",
                                     section: "B", school: "SCS", major: "CS", year: "2026")
  end
  let(:course) do
    instance_double(Course, assessment_categories: ["Labs"], assessments:,
                            course_user_data: [cud])
  end
  let(:matrix) do
    instance_double(GradeMatrix, has_category?: true, has_assessment?: true, has_cud?: true)
  end
  let(:submission) { instance_double(Submission, version: 3) }
  let(:aud_relation) {
    double(find_by: instance_double(AssessmentUserDatum, latest_submission: submission))
  }

  before do
    allow(course).to receive(:assessments_with_category).with("Labs").and_return([assessment])
    allow(assessment).to receive(:assessment_user_data).and_return(aud_relation)
    allow(helper).to receive(:url_for).and_return("/gradebook/11")
    allow(helper).to receive(:history_url).and_return("/history/11/7")
  end

  describe "#gradebook_columns" do
    it "adds assessment, version, category, average, and identity columns" do
      columns = helper.gradebook_columns(matrix, course)
      expect(columns.pluck(:id)).to include("email", "lab", "lab_version", "Labs", "average",
                                            "email_right")
    end

    it "omits categories and assessments absent from the matrix" do
      allow(matrix).to receive(:has_category?).and_return(false)
      expect(helper.gradebook_columns(matrix, course).pluck(:id)).not_to include("lab", "Labs")
    end
  end

  describe "#gradebook_rows" do
    before do
      allow(matrix).to receive(:cell).and_return(
        "final_score" => 91.234, "submission_status" => "Submitted", "grade_type" => "normal",
        "end_at" => Time.current, "grace_days" => nil, "late_days" => 2
      )
      allow(matrix).to receive(:category_average).and_return(92.345)
      allow(matrix).to receive(:course_average).and_return(93.456)
    end

    it "builds escaped, rounded rows with submission metadata and totals" do
      row = helper.gradebook_rows(matrix, course).first
      expect(row).to include(
        "email" => "&lt;student@example.com&gt;", "first_name" => "&lt;First&gt;",
        "lab_version" => 3, "lab" => 91.2, "Labs_category_average" => 92.3,
        "course_average" => 93.5, "grace_days" => 0, "late_days" => 2
      )
    end

    it "filters by section and lecture" do
      expect(helper.gradebook_rows(matrix, course, "other")).to be_empty
      expect(helper.gradebook_rows(matrix, course, nil, "other")).to be_empty
      expect(helper.gradebook_rows(matrix, course, "B", "A")).not_to be_empty
    end
  end

  describe "CSV helpers" do
    before do
      allow(matrix).to receive(:cell).and_return(
        "status" => 88.125, "version" => 3, "grace_days" => 1, "late_days" => 2
      )
      allow(matrix).to receive(:category_average).and_return(89.5)
      allow(matrix).to receive(:course_average).and_return(90.5)
    end

    it "builds a header for available assessments and categories" do
      expect(helper.csv_header(matrix, course)).to include("lab", "version", "Labs Average",
                                                           "Course Average")
    end

    it "exports student information, statuses, versions, and late-day totals" do
      rows = CSV.parse(helper.gradebook_csv(matrix, course))
      expect(rows.first).to eq(helper.csv_header(matrix, course))
      expect(rows.second).to eq([
                                  "<student@example.com>", "<First>", "Last", "A", "B",
                                  "SCS", "CS", "2026", "1", "2", "88.1", "3", "89.5", "90.5"
                                ])
    end
  end

  describe "#formatted_status" do
    it "rounds floating-point statuses and preserves strings" do
      expect(helper.formatted_status(1.234)).to eq(1.2)
      expect(helper.formatted_status("Missing")).to eq("Missing")
    end

    it "throws for unsupported status values" do
      expect { helper.formatted_status(nil) }.to raise_error(UncaughtThrowError)
    end
  end

  it "builds a gradebook regeneration URL" do
    helper.regenerate_url
    expect(helper).to have_received(:url_for).with(controller: :gradebooks, action: :invalidate)
  end
end
