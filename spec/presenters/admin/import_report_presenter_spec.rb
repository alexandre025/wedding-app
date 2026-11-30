require "rails_helper"

RSpec.describe Admin::ImportReportPresenter do
  subject(:presenter) { described_class.new(import) }

  let(:melchior) { create(:family, name: "Melchior") }

  let(:import) do
    create(:import, report: {
      "families" => [
        { "name" => "Melchior", "family_id" => melchior.id, "created" => false, "members" => [
          { "first_name" => "Mélanie", "email" => "melanie@exemple.fr", "added" => false },
          { "first_name" => "Sylvain", "email" => nil, "added" => true }
        ] },
        { "name" => "Roux", "family_id" => melchior.id + 1, "created" => true, "members" => [
          { "first_name" => "Élodie", "email" => nil, "added" => true }
        ] },
        { "name" => "Dubois", "family_id" => melchior.id + 2, "created" => false, "members" => [
          { "first_name" => "Hélène", "email" => nil, "added" => false }
        ] }
      ]
    })
  end

  describe "#families_created_count" do
    it "counts the families the import created" do
      expect(presenter.families_created_count).to eq(1)
    end
  end

  describe "#members_added_count" do
    it "counts the members the import created, in new and existing families alike" do
      expect(presenter.members_added_count).to eq(2)
    end
  end

  describe "#members_present_count" do
    it "counts the members that were already there" do
      expect(presenter.members_present_count).to eq(2)
    end
  end

  describe "#changed_families" do
    it "keeps new families and existing ones that gained a member, in file order" do
      expect(presenter.changed_families.map(&:name)).to eq(%w[Melchior Roux])
    end
  end

  describe "#unchanged_families" do
    it "keeps the families the import left as they were" do
      expect(presenter.unchanged_families.map(&:name)).to eq(%w[Dubois])
    end
  end

  describe "#families" do
    it "links only to families that still exist" do
      expect(presenter.families.map(&:linkable)).to eq([ true, false, false ])
    end
  end
end
