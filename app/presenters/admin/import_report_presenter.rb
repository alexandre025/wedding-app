class Admin::ImportReportPresenter
  ReportFamily = Struct.new(:name, :family_id, :created, :members, :linkable, keyword_init: true) do
    def changed? = created || members.any?(&:added)
  end

  ReportMember = Struct.new(:first_name, :email, :added, keyword_init: true)

  attr_reader :imported_at, :families

  def initialize(import)
    @imported_at = import.created_at

    entries = import.report.fetch("families")
    linkable_ids = ::Family.where(id: entries.map { it["family_id"] }).ids.to_set

    @families = entries.map do |entry|
      ReportFamily.new(
        name: entry["name"],
        family_id: entry["family_id"],
        created: entry["created"],
        linkable: linkable_ids.include?(entry["family_id"]),
        members: entry["members"].map { ReportMember.new(**it.symbolize_keys) }
      )
    end
  end

  def families_created_count = families.count(&:created)

  def members_added_count = members.count(&:added)

  def members_present_count = members.count { !it.added }

  def changed_families = families.select(&:changed?)

  def unchanged_families = families.reject(&:changed?)

  private
    def members = families.flat_map(&:members)
end
