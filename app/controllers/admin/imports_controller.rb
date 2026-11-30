class Admin::ImportsController < Admin::BaseController
  def show
    @report = Admin::ImportReportPresenter.new(Import.find(params[:id]))
  end

  def new
    @form = Admin::ImportForm.new
  end

  def create
    @form = Admin::ImportForm.new

    if @form.submit(import_params)
      redirect_to admin_import_path(@form.import), notice: t("admin.imports.create.imported")
    else
      render :new, status: :unprocessable_content
    end
  end

  private
    def import_params
      params.fetch(:import, {})
    end
end
