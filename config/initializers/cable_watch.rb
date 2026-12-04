# The thread that brings the open pages their changes can end without a word,
# and then no page changes by itself until Puma restarts (#151). CableWatch
# looks at it every 10 s and restarts Puma itself. It starts after the
# initialization: the server of Action Cable is configured by then, and
# CableWatch is a class of the application.
Rails.application.config.after_initialize { CableWatch.start }
