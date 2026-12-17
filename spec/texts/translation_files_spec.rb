require "rails_helper"

# USR-10: the application in Latvian and in Russian. The English files say
# which texts there are; the two languages have each of them, worded by the
# terms agreed for the things of the system.
RSpec.describe "TranslationFiles" do
  # What is the same in every language: a name, a unit, a code. #322: the
  # names of the browsers and of the systems of the devices signed in.
  def same
    /\A(?:[^A-Za-z]|%\{\w+\}|<[^>]+>|SOS|API|Traccar(?:\ Client)?|Google|Gravatar|ALTCHA|Altcha|OpenMapTiles|OpenStreetMap|
       Chrome|Edge|Firefox|Opera|Safari|Samsung\ Internet|Android|ChromeOS|iOS|Linux|macOS|Windows|min|km|m|EN|LV|RU|OK)*\z/x
  end

  def counted?(node) = node.is_a?(Hash) && node.any? && (node.keys - %w[ zero one two few many other ]).empty?

  def leaves(node, path = [])
    return { path.join(".") => node } if !node.is_a?(Hash) || counted?(node)

    node.reduce({}) { |found, (key, value)| found.merge(leaves(value, path + [ key ])) }
  end

  # The texts of the application's own files of a language, each by its key;
  # a text with a count is kept whole, with its forms.
  def texts(language)
    Rails.root.glob("config/locales/#{language}{.yml,/*.yml}").map { |file| YAML.load_file(file).fetch(language) }
         .reduce({}) { |all, tree| all.merge(leaves(tree)) }
  end

  def english = @english ||= texts("en")

  def places(text) = text.to_s.scan(/%\{\w+\}/).uniq.sort

  def markup(text) = text.to_s.scan(%r{</?[a-z][a-z0-9]*}i).sort

  # Each text beside the English text it stands for: a simple text by its
  # key, and every form of a text with a count by the key and the form, beside
  # the English form of several. A format of a date is an order, the same in
  # every language (BR-10), and is left out.
  def worded(own)
    own.reject { |key, _| key.include?(".formats.") }.flat_map do |key, text|
      next [ [ key, text, english[key] ] ] if text.is_a?(String) && english[key].is_a?(String)
      next [] unless counted?(text) && counted?(english[key])

      text.map { |form, words| [ "#{key}.#{form}", words, english[key].fetch("other"), form.in?(%w[ zero one ]) ] }
    end
  end

  # The form of one thing, or of none, may leave the number out; no other text may.
  def same_places?(text, source, without_number)
    left_out = places(source) - places(text)
    (places(text) - places(source)).empty? && (left_out.empty? || (without_number && left_out == [ "%{count}" ]))
  end

  shared_examples "a language of the application" do |language, terms|
    let(:own) { texts(language) }

    it "has a text for every key of the English files, and none left over", :aggregate_failures do
      expect(english.keys - own.keys).to be_empty
      # The standard messages of Rails may be worded anew for a language: its gem words them for a masculine name.
      expect((own.keys - english.keys).reject { |key| key.start_with?("errors.messages.") }).to be_empty
      expect(own.select { |_, text| text.is_a?(String) && text.strip.empty? }.keys).to be_empty
    end

    # A form that is missing would be replaced by the form "other" without a word of warning.
    it "gives a text with a count the form of every number, by the rule of the language" do
      rule = I18n.t(:"i18n.plural.rule", locale: language, resolve: false)
      needed = [ *0..200, 1.5 ].map { |count| rule.call(count).to_s }.uniq
      without = english.select { |_, text| counted?(text) }.keys.reject { |key| own[key].is_a?(Hash) && (needed - own[key].keys).empty? }

      expect([ needed.size > 1, without ]).to eq([ true, [] ])
    end

    it "keeps the places for data of each English text, in every form of a text with a count, and the tags of a text with markup",
       :aggregate_failures do
      expect(worded(own).reject { |_, text, source, without_number| same_places?(text, source, without_number) }.map(&:first)).to be_empty
      expect(worded(own).select { |key, text, source| key.include?("_html") && markup(text) != markup(source) }.map(&:first)).to be_empty
    end

    it "leaves no text the same as the English one, but what is the same in every language" do
      expect(worded(own).select { |_, text, source| text == source && !text.match?(same) }.map(&:first)).to be_empty
    end

    it "names the things of the system by the agreed terms, in the keys that name them" do
      named = terms.to_h { |scope, words| [ scope, words.to_h { |key, _| [ key, own["#{scope}.#{key}"] ] } ] }

      expect(named).to eq(terms)
    end

    # BR-10: the standard texts of the gem have formats of their own for each language.
    it "writes a date and a time as the English pages do" do
      moment = Time.zone.local(2026, 10, 6, 9, 5)

      expect([ I18n.l(moment, locale: language), I18n.l(moment.to_date, locale: language) ]).to eq([ "06.10.2026 09:05", "06.10.2026" ])
    end
  end

  describe "Latvian" do
    it_behaves_like "a language of the application", "lv", {
      "enums.call.priority" => { "low" => "Zema", "normal" => "Parasta", "high" => "Augsta", "critical" => "Kritiska" },
      "enums.call.status" => { "pending" => "Gaida", "dispatched" => "Grupa nosūtīta", "accepted" => "Pieņemts", "on_scene" => "Uz vietas",
                               "closed" => "Slēgts", "cancelled" => "Atcelts" },
      "enums.patrol_car.status" => { "available" => "Brīva", "out_of_service" => "Nav dienestā" },
      "enums.alarm_call.alarm_type" => { "intrusion" => "Ielaušanās", "fire" => "Ugunsgrēks", "panic" => "Panikas poga",
                                         "tamper" => "Iekārtas atvēršana", "power_failure" => "Elektroapgādes traucējums" },
      "enums.call.outcome" => { "false_alarm" => "Viltus trauksme", "intrusion_confirmed" => "Ielaušanās apstiprināta",
                                "fire_confirmed" => "Ugunsgrēks apstiprināts", "technical_fault" => "Tehniska kļūme",
                                "help_given" => "Palīdzība sniegta", "other" => "Cits" },
      "enums.user.role" => { "dispatcher" => "Dispečers", "supervisor" => "Maiņas vadītājs", "administrator" => "Administrators",
                             "crew" => "Mobilā grupa" },
      "application.menu" => { "board" => "Pults", "calls" => "Izsaukumi", "sites" => "Objekti", "cars" => "Automašīnas" },
      "application.account" => { "users" => "Lietotāji", "tracking" => "Izsekošana", "settings" => "Iestatījumi", "profile" => "Profils",
                                 "sign_out" => "Iziet" },
      "calls.steps" => { "dispatch" => "Nosūtīt grupu", "accepted" => "Pieņemts", "arrived" => "Ieradās", "close" => "Slēgt",
                         "cancel" => "Atcelt", "send_another" => "Nosūtīt vēl vienu grupu" },
      "calls.index" => { "register" => "Reģistrēt izsaukumu" }, "sessions.new" => { "submit" => "Ieiet" },
      "enums.user.theme" => { "system" => "Sistēmas", "light" => "Gaišā", "dark" => "Tumšā" },
      "application.theme" => { "label" => "Tēma", "button" => "Tēma: %{theme}" },
      "language" => { "name" => "Latviešu" }
    }

    it "has no Cyrillic letter" do
      expect(worded(texts("lv")).select { |_, text, _| text.match?(/\p{Cyrillic}/) }.map(&:first)).to be_empty
    end

    # After 0, 10 to 20, 30, 40 … Latvian puts the thing counted in the
    # genitive; the rule of the gem has no form for that.
    it "counts 21 as one, 22 as several, and 12 or 30 as a number of", :aggregate_failures do
      counted = [ 0, 1, 2, 9, 10, 11, 12, 19, 20, 21, 22, 30, 101, 111, 1.5 ].group_by { |count| I18n.t("calls.index.count", count:, locale: :lv).split.last }

      expect(counted)
        .to eq("izsaukumu" => [ 0, 10, 11, 12, 19, 20, 30, 111 ], "izsaukums" => [ 1, 21, 101 ], "izsaukumi" => [ 2, 9, 22, 1.5 ])
      expect(I18n.t("models.call_cleanup.matching", count: 20, locale: :lv)).to include("20")
      # What is no number is counted as several, never a failure.
      expect([ "12", 1..5 ].map { |count| I18n.t("calls.index.count", count:, locale: :lv).split.last }.uniq).to eq(%w[ izsaukumi ])
    end

    it "words a refusal of a length with the word its own hints use for a character" do
      refusals = %w[ too_long too_short ].flat_map { |refusal| [ 1, 2, 10 ].map { |count| I18n.t("errors.messages.#{refusal}", count:, locale: :lv) } }

      expect(refusals).to all(include("rakstzīm"))
    end
  end

  describe "Russian" do
    it_behaves_like "a language of the application", "ru", {
      "enums.call.priority" => { "low" => "Низкий", "normal" => "Обычный", "high" => "Высокий", "critical" => "Критический" },
      "enums.call.status" => { "pending" => "Ожидает", "dispatched" => "Машина отправлена", "accepted" => "Принят", "on_scene" => "На месте",
                               "closed" => "Закрыт", "cancelled" => "Отменён" },
      "enums.patrol_car.status" => { "available" => "Свободна", "out_of_service" => "Не на службе" },
      "enums.alarm_call.alarm_type" => { "intrusion" => "Проникновение", "fire" => "Пожар", "panic" => "Тревожная кнопка",
                                         "tamper" => "Вскрытие устройства", "power_failure" => "Отключение питания" },
      "enums.call.outcome" => { "false_alarm" => "Ложная тревога", "intrusion_confirmed" => "Проникновение подтверждено",
                                "fire_confirmed" => "Пожар подтверждён", "technical_fault" => "Техническая неисправность",
                                "help_given" => "Помощь оказана", "other" => "Другое" },
      "enums.user.role" => { "dispatcher" => "Диспетчер", "supervisor" => "Старший смены", "administrator" => "Администратор",
                             "crew" => "Экипаж" },
      "application.menu" => { "board" => "Пульт", "calls" => "Вызовы", "sites" => "Объекты", "cars" => "Машины" },
      "application.account" => { "users" => "Пользователи", "tracking" => "Слежение", "settings" => "Настройки", "profile" => "Профиль",
                                 "sign_out" => "Выйти" },
      "calls.steps" => { "dispatch" => "Отправить машину", "accepted" => "Принят", "arrived" => "Прибыл", "close" => "Закрыть",
                         "cancel" => "Отменить", "send_another" => "Отправить ещё машину" },
      "calls.index" => { "register" => "Зарегистрировать вызов" }, "sessions.new" => { "submit" => "Войти" },
      "enums.user.theme" => { "system" => "Как в системе", "light" => "Светлая", "dark" => "Тёмная" },
      "application.theme" => { "label" => "Тема", "button" => "Тема: %{theme}" },
      "language" => { "name" => "Русский" }
    }

    it "is written in Cyrillic, but what is the same in every language" do
      expect(worded(texts("ru")).reject { |_, text, _| text.match?(same) || text.match?(/\p{Cyrillic}/) }.map(&:first)).to be_empty
    end
  end
end
