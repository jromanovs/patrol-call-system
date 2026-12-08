module Api
  # PRT-05, EVT-04: the address of the exchange, where the installation of a
  # partner sends its messages: with the key we issued it, signed as Standard
  # Webhooks with the secret of that key, at a time near the server's. Each
  # message is taken once; every request of a known partner is recorded.
  class ExchangeController < ActionController::API
    include ActionController::HttpAuthentication::Token::ControllerMethods

    # BR-33: the requests of each partner within the last minute, in this process.
    COUNTS = ActiveSupport::Cache::MemoryStore.new
    # EVT-02: a message older or newer than this is refused.
    SKEW = 5.minutes

    wrap_parameters false

    before_action :authenticate
    rate_limit to: 60, within: 1.minute, by: -> { @partner.id }, store: COUNTS,
               with: -> { answer(:too_many_requests, "More than 60 requests within a minute") }

    def create
      return (@again = true) && head(:ok) if taken_before?

      status = take(JSON.parse(request.raw_post))
      return answer(status, "The message cannot be taken") unless status == :ok

      @partner.taken_with(@which)
      head :ok
    rescue JSON::ParserError, ActiveRecord::RecordInvalid, CallStep::Refused
      answer(:unprocessable_content, "The message cannot be taken")
    end

    # HND-16: a handover as this installation holds it, for the partner that
    # disagrees about it.
    def show
      handover = @partner.handovers.find_by(number: params[:number].to_s)
      return answer(:not_found, "No such handover") unless handover

      render json: handover.slice(:number, :status, :reason, *HandoverSync::TIMES)
    end

    # EXP-04: the handovers with this partner of a period, as this
    # installation holds them, for the partner that compares its list.
    def index = render(json: { handovers: CallOutList.new(params.permit(:from, :to)).listing(@partner) })

    # EVT-06: also a request refused before the action.
    def process_action(...)
      super.tap { record if @partner }
    end

    private

    def authenticate
      @partner, @which = Partner.by_key(authenticate_with_http_token { |key, _options| key })
      answer(:unauthorized, "Send the key of a partner and the signature of the message") unless @partner && signed?
    end

    def signed?
      id = request.headers["webhook-id"]
      time = request.headers["webhook-timestamp"].to_s
      return false unless id.present? && fresh?(time)

      expected = Webhook.signature(@partner.inbound_secret(@which), id, time, request.raw_post)
      request.headers["webhook-signature"].to_s.split.any? { |signature| ActiveSupport::SecurityUtils.secure_compare(signature, expected) }
    end

    def fresh?(time) = time.match?(/\A\d+\z/) && (Time.current.to_i - time.to_i).abs <= SKEW

    def taken_before? = @partner.exchange_records.exists?(message_id: request.headers["webhook-id"])

    # PRT-04, PRT-07, PRT-09, HND-09: what each kind of message changes, and
    # the answer to it.
    def take(message)
      @type = message["type"]
      data = message["data"].to_h
      case @type
      when "partner.rules", "site.shared", "site.withdrawn" then take_site_or_rules(data) && :ok
      when *HandoverMessage::TYPES then HandoverMessage.take(@partner, @type, data)
      else :unprocessable_content
      end
    end

    def take_site_or_rules(data)
      case @type
      when "partner.rules" then @partner.update!(their_rules: data.slice(*Partner::RULES))
      when "site.shared" then PartnerSite.receive(@partner, data)
      else @partner.partner_sites.find_by(site_ref: data["site_ref"].to_s)&.update!(active: false) || true
      end
    end

    def answer(status, error) = render(json: { error: }, status:)

    def record
      id = request.headers["webhook-id"]
      kind = action_name == "create" ? "POST /exchange/v1/messages" : "GET /exchange/v1/handovers"
      @partner.exchange_records.create!(direction: :received, kind:, status: response.status,
                                        reference: [ @type, id ].compact.join(", ").presence, at: Time.current,
                                        message_id: (id if response.status == 200 && !@again))
    end
  end
end
