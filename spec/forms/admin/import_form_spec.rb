require "rails_helper"

RSpec.describe Admin::ImportForm do
  subject(:form) { described_class.new }

  describe "#submit" do
    let(:csv) do
      <<~CSV
        id,famille,prénom,email,âge
        1,Melchior,Mélanie,melanie@exemple.fr,Adulte
        1,Melchior,Sylvain,,Adulte
        2,Roux,Élodie,Elodie@Exemple.fr,
        2,Roux,Jules,,Enfant
      CSV
    end
    let(:params) { { file: upload(csv) } }

    def upload(content) = Rack::Test::UploadedFile.new(StringIO.new(content), "text/csv", original_filename: "invites.csv")

    def report_families = form.import.report.fetch("families")

    it "creates each family with its members and stamps the sheet id" do
      expect { form.submit(params) }.to change(Family, :count).by(2).and change(FamilyMember, :count).by(4)

      melchior = Family.find_by!(import_id: "1")
      expect(melchior.name).to eq("Melchior")
      expect(melchior.family_members.map(&:first_name)).to eq(%w[Mélanie Sylvain])
    end

    it "normalizes emails and maps the French age labels" do
      form.submit(params)

      expect(FamilyMember.find_by!(first_name: "Élodie")).to have_attributes(email: "elodie@exemple.fr", age_group: FamilyMember::ADULT)
      expect(FamilyMember.find_by!(first_name: "Jules").age_group).to eq(FamilyMember::KID)
    end

    it "records what it added in the import report" do
      form.submit(params)

      expect(report_families.map { it.values_at("name", "created") }).to eq([ [ "Melchior", true ], [ "Roux", true ] ])
      expect(report_families.first["members"]).to all(include("added" => true))
    end

    context "when the file was already imported" do
      before { described_class.new.submit(file: upload(csv)) }

      it "creates nothing and reports every member as present" do
        expect { form.submit(params) }.not_to change(FamilyMember, :count)
        expect(report_families).to all(include("created" => false))
        expect(report_families.flat_map { it["members"] }).to all(include("added" => false))
      end
    end

    context "when a family with that sheet id has been renamed in the sheet" do
      let!(:family) { create(:family, name: "Melchior-Dupont", import_id: "1") }

      it "keeps the family and its name" do
        expect { form.submit(params) }.to change(Family, :count).by(1)
        expect(family.reload.name).to eq("Melchior-Dupont")
        expect(family.family_members.count).to eq(2)
      end
    end

    context "when a family was entered by hand under the same name" do
      let!(:family) { create(:family, name: "Melchior") }
      let!(:melanie) { create(:family_member, family:, first_name: "mélanie", attends: true) }

      it "adopts it, adds only the new members and leaves the answers alone" do
        expect { form.submit(params) }.to change(FamilyMember, :count).by(3)

        expect(family.reload.import_id).to eq("1")
        expect(family.family_members.map(&:first_name)).to eq(%w[mélanie Sylvain])
        expect(melanie.reload.attends).to be(true)
      end
    end

    context "when two families share the name in the database" do
      let(:csv) { "id,famille,prénom\n7,Martin,Paul\n" }
      let!(:other) { create(:family, name: "Martin") }
      let!(:paul_family) { create(:family, name: "Martin") }

      before do
        create(:family_member, family: other, first_name: "Inès")
        create(:family_member, family: paul_family, first_name: "Paul")
      end

      it "picks the one whose members match" do
        expect { form.submit(params) }.not_to change(FamilyMember, :count)
        expect(paul_family.reload.import_id).to eq("7")
        expect(other.reload.import_id).to be_nil
      end
    end

    context "when the sheet holds two families of the same name" do
      let(:csv) { "id,famille,prénom\n3,Martin,Paul\n4,Martin,Inès\n" }

      it "keeps them apart by id" do
        expect { form.submit(params) }.to change(Family, :count).by(2)
        expect(Family.where(name: "Martin").map { [ it.import_id, it.family_members.map(&:first_name) ] })
          .to contain_exactly([ "3", [ "Paul" ] ], [ "4", [ "Inès" ] ])
      end
    end

    context "when the file starts with a byte-order mark and has trailing empty rows" do
      let(:csv) { "\u{FEFF}Id,Famille,Prenom\n1,Melchior,Mélanie\n,,\n" }

      it "reads it" do
        expect { form.submit(params) }.to change(FamilyMember, :count).by(1)
      end
    end

    context "when one row is invalid" do
      let(:csv) { super() + "3,Bernard,Hugo,pas-une-adresse,\n" }

      it "writes nothing and names the line" do
        expect { form.submit(params) }.not_to change(Family, :count)
        expect(form.import).to be_nil
        expect(form.errors[:base]).to eq([ I18n.t("activemodel.errors.models.admin/import_form.attributes.base.row",
          line: 6, detail: I18n.t("errors.attributes.email.invalid")) ])
      end
    end

    context "when an email already belongs to another family" do
      let(:csv) { "id,famille,prénom,email\n1,Melchior,Mélanie,melanie@exemple.fr\n" }

      before { create(:family_member, email: "melanie@exemple.fr") }

      it "refuses the row" do
        expect { form.submit(params) }.not_to change(Family, :count)
        expect(form.errors[:base].sole).to include(I18n.t("errors.attributes.email.taken"))
      end
    end

    context "when an id is shared by two family names" do
      let(:csv) { "id,famille,prénom\n1,Melchior,Mélanie\n1,Roux,Élodie\n" }

      it "refuses the file" do
        expect(form.submit(params)).to be(false)
        expect(form.errors[:base]).to eq([ I18n.t("activemodel.errors.models.admin/import_form.attributes.base.inconsistent_family",
          line: 3, id: "1", name: "Melchior") ])
      end
    end

    context "when a row has no id or an unknown age" do
      let(:csv) { "id,famille,prénom,âge\n,Melchior,Mélanie,\n2,Roux,Élodie,Senior\n" }

      it "lists both" do
        expect(form.submit(params)).to be(false)
        expect(form.errors.details[:base].map { it[:error] }).to eq(%i[blank_id unknown_age_group])
      end
    end

    context "when a column is missing" do
      let(:csv) { "famille,prénom\nMelchior,Mélanie\n" }

      it "refuses the file" do
        expect(form.submit(params)).to be(false)
        expect(form.errors.details[:base]).to eq([ { error: :missing_columns, columns: "id" } ])
      end
    end

    context "when the file is not a CSV" do
      let(:csv) { "\xFF\xFE\x00".b }

      it "refuses the file" do
        expect(form.submit(params)).to be(false)
        expect(form.errors.details[:base]).to eq([ { error: :unreadable } ])
      end
    end

    context "when no file is sent" do
      let(:params) { {} }

      it "asks for one" do
        expect(form.submit(params)).to be(false)
        expect(form.errors[:file]).to eq([ I18n.t("activemodel.errors.models.admin/import_form.attributes.file.blank") ])
      end
    end
  end
end
