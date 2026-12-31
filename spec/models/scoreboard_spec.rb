require "rails_helper"

RSpec.describe Scoreboard, type: :model do
  subject(:scoreboard) { described_class.new(assessment:, banner: " banner ", colspec:) }

  let(:assessment) { build_stubbed(:assessment) }
  let(:colspec) { '{"scoreboard":[{"hdr":"Total"}]}' }

  before do
    allow(assessment).to receive(:dump_yaml)
  end

  it "belongs to an assessment and serializes its public fields" do
    expect(scoreboard).to be_valid
    expect(scoreboard.serialize).to include("banner" => "banner", "colspec" => colspec)
    expect(scoreboard.serialize).not_to have_key("assessment_id")
  end

  it "allows a blank column specification" do
    scoreboard.colspec = ""
    expect(scoreboard).to be_valid
  end

  it "allows asc and img column options" do
    scoreboard.colspec = '{"scoreboard":[{"hdr":"Speed","asc":true,"img":false}]}'
    expect(scoreboard).to be_valid
  end

  shared_examples "an invalid column specification" do |value, message|
    it "rejects #{value.inspect}" do
      scoreboard.colspec = value
      expect(scoreboard).not_to be_valid
      expect(scoreboard.errors[:colspec].join).to include(message)
    end
  end

  include_examples "an invalid column specification", "not json", "unexpected token"
  include_examples "an invalid column specification", "[]", "must be a hash object"
  include_examples "an invalid column specification", '{}', "missing 'scoreboard'"
  include_examples "an invalid column specification", '{"scoreboard":[]}',
                   "must be a non-empty array"
  include_examples "an invalid column specification", '{"scoreboard":[1]}', "is not a hash object"
  include_examples "an invalid column specification", '{"scoreboard":[{}]}', "missing a 'hdr'"
  include_examples "an invalid column specification",
                   '{"scoreboard":[{"hdr":"Total","unknown":true}]}', "unknown key"
end
