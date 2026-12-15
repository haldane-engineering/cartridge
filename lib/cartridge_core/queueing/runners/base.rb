# frozen_string_literal: true

class CartridgeCore::Queueing::Runners::Base
  class << self
    def anonymized_worker
      raise NotImplementedError
    end

    def running?
      raise NotImplementedError
    end
  end

  def start(*args)
    raise NotImplementedError
  end
end
