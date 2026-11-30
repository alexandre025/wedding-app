class Admin::ImportForm < ApplicationForm
  REQUIRED_COLUMNS = %w[id famille prenom].freeze

  Row = Data.define(:line, :import_id, :family_name, :first_name, :email, :age_group)

  attribute :file

  validates :file, presence: true

  attr_reader :import

  def perform
    groups = read_rows.group_by(&:import_id)
    check_family_names(groups)
    return false if errors.any?

    Import.transaction do
      report = groups.map { |import_id, rows| import_family(import_id, rows) }
      raise ActiveRecord::Rollback if errors.any?

      @import = Import.create!(report: { "families" => report })
    end

    errors.none?
  end

  private
    def read_rows
      table = parse_table
      return [] unless table

      missing = REQUIRED_COLUMNS - table.headers
      return add_error(:missing_columns, columns: missing.to_sentence) if missing.any?

      rows = table.each.with_index(2).filter_map do |row, line|
        build_row(row, line) unless row.fields.all?(&:blank?)
      end
      rows.presence || add_error(:empty)
    end

    def parse_table
      content = file.read.dup.force_encoding(Encoding::UTF_8).delete_prefix("\u{FEFF}") if file.respond_to?(:read)
      raise CSV::MalformedCSVError.new("not UTF-8", 1) unless content&.valid_encoding?

      CSV.parse(content, headers: true, header_converters: ->(header) { fold(header) })
    rescue CSV::MalformedCSVError
      add_error(:unreadable)
      nil
    end

    def build_row(row, line)
      import_id = row["id"].to_s.strip
      family_name = row["famille"].to_s.strip
      age_group = age_group_for(row["age"])

      add_error(:blank_id, line:) if import_id.empty?
      add_error(:blank_family, line:) if family_name.empty?
      add_error(:unknown_age_group, line:, value: row["age"].strip) unless age_group

      Row.new(line:, import_id:, family_name:, first_name: row["prenom"].to_s.strip,
        email: row["email"]&.strip&.downcase.presence, age_group:)
    end

    def check_family_names(groups)
      groups.each do |import_id, rows|
        name = rows.first.family_name

        rows.reject { it.family_name == name }.each do |row|
          add_error(:inconsistent_family, line: row.line, id: import_id, name:)
        end
      end
    end

    def import_family(import_id, rows)
      family = Family.find_by(import_id:) || family_named(rows.first.family_name, rows)
      created = family.nil?

      if created
        family = Family.new(import_id:)
        Admin::FamilyForm.new(family).submit!(name: rows.first.family_name)
      elsif family.import_id.nil?
        family.update!(import_id:)
      end

      members = rows.map { |row| import_member(family, row) }

      { "name" => family.name, "family_id" => family.id, "created" => created, "members" => members }
    end

    def family_named(name, rows)
      candidates = Family.where(name:, import_id: nil).includes(:family_members).to_a
      return candidates.first if candidates.one?

      best = candidates.max_by { shared_members(it, rows) }
      best if best && shared_members(best, rows).positive?
    end

    def shared_members(family, rows) = rows.count { |row| member_for(family, row) }

    def member_for(family, row)
      family.family_members.find do |member|
        member.first_name.casecmp?(row.first_name) || (row.email.present? && member.email == row.email)
      end
    end

    def import_member(family, row)
      member = member_for(family, row)
      return member_entry(member, added: false) if member

      member = family.family_members.build
      form = Admin::FamilyMemberForm.new(member)

      unless form.submit(first_name: row.first_name, email: row.email, age_group: row.age_group)
        form.errors.each { |error| add_error(:row, line: row.line, detail: error.message) }
      end

      member_entry(member, added: true)
    end

    def member_entry(member, added:)
      { "first_name" => member.first_name, "email" => member.email, "added" => added }
    end

    def age_group_for(value)
      return FamilyMember::ADULT if value.blank?

      age_groups_by_label[fold(value)]
    end

    def age_groups_by_label
      @age_groups_by_label ||= FamilyMember::AGE_GROUPS.each_with_object({}) do |group, labels|
        labels[fold(group)] = group
        labels[fold(I18n.t("admin.family_members.age_groups.#{group}"))] = group
      end
    end

    def fold(text) = I18n.transliterate(text.to_s.strip).downcase

    def add_error(type, **options)
      errors.add(:base, type, **options)
      []
    end
end
