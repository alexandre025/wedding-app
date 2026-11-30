require "rails_helper"

RSpec.describe "The admin import screens" do
  let(:guests) { fixture_file_upload("guests.csv", "text/csv") }

  it "asks for credentials on every action" do
    get new_admin_import_path
    expect(response).to have_http_status(:unauthorized)

    post admin_imports_path, params: { import: { file: guests } }
    expect(response).to have_http_status(:unauthorized)

    get admin_import_path(create(:import))
    expect(response).to have_http_status(:unauthorized)
  end

  describe "GET /admin/imports/new" do
    it "explains the expected columns" do
      get new_admin_import_path, headers: admin_headers

      expect(response).to have_http_status(:success)
      assert_select "h1", text: I18n.t("admin.imports.new.title")
      assert_select "dd", text: I18n.t("admin.imports.new.column_notes.age")
      assert_select "input[type=file][name=?]", "import[file]"
    end
  end

  describe "POST /admin/imports" do
    it "imports the guests and shows the report" do
      expect { post admin_imports_path, params: { import: { file: guests } }, headers: admin_headers }
        .to change(Family, :count).by(2).and change(FamilyMember, :count).by(4)

      expect(response).to redirect_to(admin_import_path(Import.last))
      follow_redirect!(headers: admin_headers)
      assert_select "p[role=status]", text: I18n.t("admin.imports.create.imported")
    end

    it "shows the errors and writes nothing when the file is refused" do
      file = Rack::Test::UploadedFile.new(StringIO.new("famille\nMelchior\n"), "text/csv", original_filename: "invites.csv")

      expect { post admin_imports_path, params: { import: { file: } }, headers: admin_headers }
        .not_to change(Import, :count)

      expect(response).to have_http_status(:unprocessable_content)
      assert_select "[role=alert] p", text: I18n.t("activemodel.errors.models.admin/import_form.attributes.base.missing_columns",
        columns: %w[id prenom].to_sentence)
    end

    it "asks for a file when none is chosen" do
      post admin_imports_path, headers: admin_headers

      expect(response).to have_http_status(:unprocessable_content)
      assert_select "[role=alert] p", text: I18n.t("activemodel.errors.models.admin/import_form.attributes.file.blank")
    end
  end

  describe "GET /admin/imports/:id" do
    let(:melchior) { create(:family, name: "Melchior", import_id: "1") }

    let(:import) do
      create(:import, report: {
        "families" => [
          { "name" => "Melchior", "family_id" => melchior.id, "created" => true, "members" => [
            { "first_name" => "Mélanie", "email" => "melanie@exemple.fr", "added" => true }
          ] },
          { "name" => "Roux", "family_id" => melchior.id + 1, "created" => false, "members" => [
            { "first_name" => "Élodie", "email" => nil, "added" => false }
          ] }
        ]
      })
    end

    it "lists what was added and what was already there" do
      get admin_import_path(import), headers: admin_headers

      expect(response).to have_http_status(:success)
      assert_select "a[href=?]", admin_family_path(melchior), text: I18n.t("admin.families.family_name", name: "Melchior")
      assert_select "li", text: /#{I18n.t("admin.imports.show.added")}/
      assert_select "h2", text: I18n.t("admin.imports.show.unchanged_title")
      assert_select "li", text: "Roux"
    end
  end
end
