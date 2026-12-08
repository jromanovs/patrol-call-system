# PRT-05: a key or a secret another installation gave us, kept so that the
# system can send it, encrypted with a key worked out from the secret key of
# the application: a copy of the database alone does not give it.
module SealedText
  module_function

  def seal(text) = encryptor.encrypt_and_sign(text)

  def open(sealed) = sealed && encryptor.decrypt_and_verify(sealed)

  def encryptor
    ActiveSupport::MessageEncryptor.new(Rails.application.key_generator.generate_key("partner keys", 32))
  end
end
