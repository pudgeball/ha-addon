# frozen_string_literal: true

require_dependency TimeframeCore::Engine.root.join("app", "controllers", "signed_firmware_controller")

class SignedFirmwareController
  skip_before_action :auto_sign_in_default_user!
end
