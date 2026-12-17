module ApplicationCable
  class Connection < ActionCable::Connection::Base
    # #322: known by its session, so that the end of the session closes it.
    identified_by :current_session

    def connect
      set_current_session || reject_unauthorized_connection
    end

    private
      def set_current_session
        self.current_session = Session.of_active_users.find_by(id: cookies.signed[:session_id])
      end
  end
end
