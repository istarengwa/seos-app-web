module Admin
  class PointRulesController < BaseController
    before_action { raise Pundit::NotAuthorizedError unless current_user.super_admin? }
    before_action :load_workspace, only: %i[index create]

    def index; end

    def create
      if params[:operation] == "publish"
        version = PointRuleVersion.find(params[:record_id])
        Points::Rules.publish!(version, actor: current_user, reason: params[:reason].to_s.strip)
        redirect_to admin_point_rules_path(family: version.family), notice: "Nouvelles règles publiées. Les écritures et accords existants sont conservés.", status: :see_other
        return
      end
      raise Exchanges::Invalid, "Action inconnue." unless params[:operation] == "simulate"
      reason = params[:reason].to_s.strip
      raise Exchanges::Invalid, "Précisez le motif du changement (500 caractères maximum)." unless reason.present? && reason.size <= 500
      immediate = params[:effective_at].blank?
      date = immediate ? 1.day.from_now : Time.zone.parse(params[:effective_at].to_s)
      raise Exchanges::Invalid, "Choisissez une date future." unless date && date > Time.current
      version = nil
      PointRuleVersion.transaction do
        version = PointRuleVersion.create!(family: @family, name: params[:name].to_s.strip, created_by: current_user, configuration: configuration, effective_at: date)
        Points::Rules.simulate!(version, actor: current_user, reason: reason, activate_now: immediate)
      end
      redirect_to admin_point_rules_path(family: @family, anchor: "point-rule-#{version.id}"), notice: "Simulation prête. Vérifiez les montants puis confirmez la publication.", status: :see_other
    rescue Exchanges::Invalid, ActiveRecord::RecordInvalid, ArgumentError => error
      @error = error.message
      load_workspace
      render :index, status: :unprocessable_content
    end

    private

    def load_workspace
      @family = params[:family].presence_in(%w[engagement valuation]) || "engagement"
      @current = PointRuleVersion.current(@family)
      @source = params[:from].present? ? PointRuleVersion.where(family: @family).find(params[:from]) : @current
      @configuration = @source&.configuration || (@family == "engagement" ? PointRuleVersion::DEFAULT_ENGAGEMENT : PointRuleVersion::DEFAULT_VALUATION)
      @versions = PointRuleVersion.where(family: @family).includes(:created_by).order(id: :desc).limit(20)
    end

    def integer(value)
      Integer(value.to_s, 10)
    rescue ArgumentError
      raise Exchanges::Invalid, "Tous les montants et seuils doivent être des nombres entiers."
    end

    def configuration
      if @family == "engagement"
        values = params.require(:configuration).permit(:welcome, :listing, :responses, :referral, :cycle_size, :share, :chain, :chain_monthly_cap, :silver_after, :gold_after, :monthly_cap, cycle: %i[bronze silver gold], written: %i[bronze silver gold], video: %i[bronze silver gold]).to_h
        values.transform_values { |value| value.is_a?(Hash) ? value.transform_values { |amount| integer(amount) } : integer(value) }
      else
        euros = integer(params[:euros_per_step]); points = integer(params[:points_per_step]); maximum = integer(params[:maximum_euros])
        raise Exchanges::Invalid, "Utilisez des tranches de 1 à 10 000 €, de 10 en 10 PS, et au maximum 200 tranches (#{Points::Budget::MAXIMUM} PS maximum)." unless (1..10_000).cover?(euros) && Points::Budget.valid_amount?(points) && maximum.positive? && (maximum % euros).zero? && (1..200).cover?(maximum / euros) && maximum / euros * points <= Points::Budget::MAXIMUM
        { "brackets" => (1..maximum / euros).map { |n| { "from_cents" => n == 1 ? 0 : (n - 1) * euros * 100 + 1, "to_cents" => n * euros * 100, "points_from" => n * points, "points_to" => n * points } } }
      end
    end
  end
end
