# PRT-01 ... PRT-09: the partners for the administrator. The list, with a
# partner in the panel beside it in three parts: the partner, what we give
# and what we return; our key and secret for it shown once.
class PartnersController < ApplicationController
  PARTS = %w[ partner give return ].freeze
  FIELDS = {
    "partner" => %i[ name registration_number base_url cooperation outbound_key_given outbound_secret_given ],
    "give" => [ :accept_minutes, :arrival_minutes, :completion_minutes, :requires_arrival_position, :requires_photo,
                :sites_kept_months, :cities, { shared_fields: [] } ],
    "return" => [ :accepts_calls, { returned_fields: [] } ]
  }.freeze

  before_action :set_partner, only: %i[ edit update destroy key ]

  # A key just issued is shown on this one page; no cache keeps it.
  def index
    authorize Partner
    @issued = flash[:partner_key]
    no_store if @issued
    @shown = Partner.find_by(id: @issued ? @issued["partner"] : params[:partner])
    @asked = @shown && params[:ask] == "delete"
    list
  end

  def new
    @partner = authorize Partner.new
    form
  end

  # PRT-01: a new partner gets our key and secret at once.
  def create
    @partner = authorize Partner.new(fields("partner"))
    @partner.save ? issue : form(status: :unprocessable_content)
  end

  def edit = form

  # Also the partner made inactive or active again from the bar of the panel.
  def update
    if @partner.update(params[:part] ? fields(part) : params.expect(partner: [ :active ]))
      redirect_to partners_path({ partner: @partner.id, part: params[:part] }.compact), notice: t(".updated"), status: :see_other
    else
      form(status: :unprocessable_content)
    end
  end

  # BR-9: a partner that exchanged with us stays.
  def destroy
    if @partner.destroy
      redirect_to partners_path, notice: t(".deleted"), status: :see_other
    else
      redirect_to partners_path(partner: @partner.id), alert: @partner.kept_reason, status: :see_other
    end
  end

  # PRT-06: a new key and secret; the old ones stay until the partner uses these.
  def key = issue

  private

  def part = PARTS.include?(params[:part]) ? params[:part] : "partner"

  helper_method :part

  # The key travels in the flash of the encrypted session, for one request.
  def issue
    replaced = @partner.inbound_key_digest.present?
    key, secret = @partner.issue_key
    flash[:partner_key] = { "partner" => @partner.id, "key" => key, "secret" => secret, "replaced" => replaced }
    redirect_to partners_path(partner: @partner.id), status: :see_other
  end

  def list
    @text = params[:q]
    @partners = Partner.list(text: @text, state: params[:state]).to_a
  end

  def form(status: :ok)
    list
    render :index, status:
  end

  def set_partner
    @partner = authorize Partner.find(params.expect(:id))
  end

  # The ticks come with an empty value first; the cities are typed in one line.
  def fields(part)
    given = params.expect(partner: FIELDS.fetch(part))
    given[:shared_fields] = given[:shared_fields].compact_blank if given.key?(:shared_fields)
    given[:returned_fields] = given[:returned_fields].compact_blank if given.key?(:returned_fields)
    given[:cities] = given[:cities].to_s.split(",") if given.key?(:cities)
    given
  end
end
